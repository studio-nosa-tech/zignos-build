#include "backend.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>
#include <QStringList>
#include <QTime>
#include <QUuid>

#ifdef Q_OS_LINUX
#include <sys/stat.h>
#endif

namespace {

constexpr auto kStatusPath = "/run/zignos-gui/status";
constexpr auto kLogPath = "/var/log/zignos-install.log";

QString quotedValue(QString line)
{
    const int eq = line.indexOf(QLatin1Char('='));
    if (eq < 0)
        return QString();
    QString value = line.mid(eq + 1).trimmed();
    if (value.size() >= 2 && value.startsWith(QLatin1Char('"'))
        && value.endsWith(QLatin1Char('"'))) {
        value = value.mid(1, value.size() - 2);
    }
    return value;
}

QString phaseText(const QString &phase)
{
    if (phase == QLatin1String("disk"))
        return QStringLiteral("ディスクの準備");
    if (phase == QLatin1String("copy"))
        return QStringLiteral("システムのコピー");
    if (phase == QLatin1String("configure"))
        return QStringLiteral("ユーザー / Live 設定");
    if (phase == QLatin1String("boot"))
        return QStringLiteral("カーネルと initramfs");
    if (phase == QLatin1String("grub"))
        return QStringLiteral("ブートローダの設定");
    if (phase == QLatin1String("finish"))
        return QStringLiteral("仕上げ");
    if (phase == QLatin1String("done"))
        return QStringLiteral("完了");
    if (phase == QLatin1String("failed"))
        return QStringLiteral("失敗");
    return QStringLiteral("準備中");
}

} // namespace

Backend::Backend(bool windowed, int windowWidth, int windowHeight,
                 int initialStep, bool demo, QObject *parent)
    : QObject(parent)
    , m_windowed(windowed)
    , m_windowWidth(windowWidth)
    , m_windowHeight(windowHeight)
    , m_initialStep(qBound(0, initialStep, 6))
    , m_demo(demo)
{
    if (m_demo) {
        m_uefi = true;
        m_grubUefi = true;
        m_grubBios = true;
        QVariantMap a;
        a.insert(QStringLiteral("dev"), QStringLiteral("/dev/nvme0n1"));
        a.insert(QStringLiteral("name"), QStringLiteral("nvme0n1"));
        a.insert(QStringLiteral("sizeText"), QStringLiteral("512 GiB"));
        a.insert(QStringLiteral("kind"), QStringLiteral("NVMe SSD"));
        a.insert(QStringLiteral("model"), QStringLiteral("ZIGNOS Virtual NVMe"));
        a.insert(QStringLiteral("detail"),
                 QStringLiteral("NVMe SSD · 512 GiB · ZIGNOS Virtual NVMe"));
        m_disks.append(a);
        QVariantMap b;
        b.insert(QStringLiteral("dev"), QStringLiteral("/dev/sda"));
        b.insert(QStringLiteral("name"), QStringLiteral("sda"));
        b.insert(QStringLiteral("sizeText"), QStringLiteral("1 TiB"));
        b.insert(QStringLiteral("kind"), QStringLiteral("SATA"));
        b.insert(QStringLiteral("model"), QStringLiteral("ZIGNOS Virtual Disk"));
        b.insert(QStringLiteral("detail"),
                 QStringLiteral("SATA · 1 TiB · ZIGNOS Virtual Disk"));
        m_disks.append(b);
        m_ramText = QStringLiteral("16 GB");
        m_networkUp = true;
        m_releaseName = QStringLiteral("ZIGNOS 2026.11.24 (demo)");
        m_versionId = QStringLiteral("2026.11.24");
    } else {
        enumerateDisks();
        readSystemInfo();
        readRelease();
    }
    buildMenus();

    m_pollTimer.setInterval(500);
    connect(&m_pollTimer, &QTimer::timeout, this, &Backend::pollStatus);
    m_demoTimer.setInterval(120);
    connect(&m_demoTimer, &QTimer::timeout, this, &Backend::demoStep);
}

int Backend::elapsed() const
{
    return m_elapsed.isValid() ? int(m_elapsed.elapsed() / 1000) : 0;
}

void Backend::enumerateDisks()
{
#ifdef Q_OS_LINUX
    const QString live = liveDisk();
    const QDir sys(QStringLiteral("/sys/block"));
    const QStringList names = sys.entryList(QDir::Dirs | QDir::NoDotAndDotDot,
                                            QDir::Name);
    for (const QString &name : names) {
        if (name.startsWith(QLatin1String("loop"))
            || name.startsWith(QLatin1String("ram"))
            || name.startsWith(QLatin1String("zram"))
            || name.startsWith(QLatin1String("sr"))
            || name.startsWith(QLatin1String("dm-"))
            || name.startsWith(QLatin1String("md"))
            || name.startsWith(QLatin1String("nbd"))) {
            continue;
        }
        if (name.startsWith(QLatin1String("mmcblk"))
            && (name.contains(QLatin1String("boot"))
                || name.contains(QLatin1String("rpmb")))) {
            continue;
        }
        const QString dev = QStringLiteral("/dev/") + name;
        if (dev == live)
            continue;
        struct stat st {};
        if (::stat(dev.toLocal8Bit().constData(), &st) != 0 || !S_ISBLK(st.st_mode))
            continue;

        QFile sizeFile(QStringLiteral("/sys/block/%1/size").arg(name));
        if (!sizeFile.open(QIODevice::ReadOnly))
            continue;
        bool ok = false;
        const qint64 sectors = sizeFile.readAll().trimmed().toLongLong(&ok);
        if (!ok || sectors <= 0)
            continue;
        const qint64 bytes = sectors * 512;

        QString model;
        QFile modelFile(QStringLiteral("/sys/block/%1/device/model").arg(name));
        if (modelFile.open(QIODevice::ReadOnly))
            model = QString::fromUtf8(modelFile.readAll()).simplified();
        if (model.isEmpty()) {
            QFile nameFile(QStringLiteral("/sys/block/%1/device/name").arg(name));
            if (nameFile.open(QIODevice::ReadOnly))
                model = QString::fromUtf8(nameFile.readAll()).simplified();
        }

        QString kind = QStringLiteral("ブロックデバイス");
        if (name.startsWith(QLatin1String("nvme")))
            kind = QStringLiteral("NVMe SSD");
        else if (name.startsWith(QLatin1String("mmcblk")))
            kind = QStringLiteral("eMMC / SD");
        else if (name.startsWith(QLatin1String("vd")))
            kind = QStringLiteral("virtio");
        else if (name.startsWith(QLatin1String("sd")))
            kind = QStringLiteral("SATA / USB");

        QString sizeText;
        if (bytes >= 1024LL * 1024 * 1024)
            sizeText = QStringLiteral("%1 GiB").arg(bytes / 1073741824.0, 0, 'f', 0);
        else
            sizeText = QStringLiteral("%1 MiB").arg(bytes / 1048576.0, 0, 'f', 0);

        QString detail = kind + QStringLiteral(" · ") + sizeText;
        if (!model.isEmpty())
            detail += QStringLiteral(" · ") + model;

        QVariantMap d;
        d.insert(QStringLiteral("dev"), dev);
        d.insert(QStringLiteral("name"), name);
        d.insert(QStringLiteral("sizeText"), sizeText);
        d.insert(QStringLiteral("kind"), kind);
        d.insert(QStringLiteral("model"), model);
        d.insert(QStringLiteral("detail"), detail);
        m_disks.append(d);
    }
#endif
}

QString Backend::liveDisk() const
{
#ifdef Q_OS_LINUX
    QFile mounts(QStringLiteral("/proc/self/mounts"));
    if (!mounts.open(QIODevice::ReadOnly))
        return QString();
    while (!mounts.atEnd()) {
        const QString line = QString::fromUtf8(mounts.readLine());
        const QStringList fields = line.split(QLatin1Char(' '), Qt::SkipEmptyParts);
        if (fields.size() < 2 || fields.at(1) != QLatin1String("/run/iso"))
            continue;
        QString source = fields.at(0);
        if (!source.startsWith(QLatin1String("/dev/")))
            return QString();
        const QString resolved = QFileInfo(source).canonicalFilePath();
        if (!resolved.isEmpty())
            source = resolved;
        const QString part = QFileInfo(source).fileName();
        const QString sysPath = QStringLiteral("/sys/class/block/") + part;
        const QString canonical = QFileInfo(sysPath).canonicalFilePath();
        const QString parent = QFileInfo(canonical).dir().dirName();
        if (!parent.isEmpty() && parent != QLatin1String("block"))
            return QStringLiteral("/dev/") + parent;
        return source;
    }
#endif
    return QString();
}

void Backend::readSystemInfo()
{
    m_uefi = QFileInfo(QStringLiteral("/sys/firmware/efi")).isDir();
    m_grubUefi = QFileInfo(QStringLiteral("/usr/lib/grub/x86_64-efi")).isDir();
    m_grubBios = QFileInfo(QStringLiteral("/usr/lib/grub/i386-pc")).isDir();

#ifdef Q_OS_LINUX
    QFile mem(QStringLiteral("/proc/meminfo"));
    if (mem.open(QIODevice::ReadOnly)) {
        while (!mem.atEnd()) {
            const QString line = QString::fromUtf8(mem.readLine());
            if (line.startsWith(QLatin1String("MemTotal:"))) {
                const QStringList fields = line.split(QRegularExpression(QStringLiteral("\\s+")),
                                                      Qt::SkipEmptyParts);
                if (fields.size() >= 2) {
                    const double kb = fields.at(1).toDouble();
                    m_ramText = QStringLiteral("%1 GB")
                                    .arg(qRound(kb * 1024.0 / 1000000000.0));
                }
                break;
            }
        }
    }
    const QDir net(QStringLiteral("/sys/class/net"));
    const QStringList ifaces = net.entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    for (const QString &iface : ifaces) {
        if (iface == QLatin1String("lo"))
            continue;
        QFile state(net.filePath(iface + QStringLiteral("/operstate")));
        if (!state.open(QIODevice::ReadOnly))
            continue;
        const QString value = QString::fromUtf8(state.readAll()).trimmed();
        if (value == QLatin1String("up") || value == QLatin1String("unknown")) {
            m_networkUp = true;
            break;
        }
    }
#endif
}

void Backend::readRelease()
{
    auto parse = [](const QString &path, QString *pretty, QString *version) {
        QFile f(path);
        if (!f.open(QIODevice::ReadOnly))
            return false;
        while (!f.atEnd()) {
            const QString line = QString::fromUtf8(f.readLine()).trimmed();
            if (line.startsWith(QLatin1String("PRETTY_NAME=")))
                *pretty = quotedValue(line);
            else if (line.startsWith(QLatin1String("VERSION_ID=")))
                *version = quotedValue(line);
        }
        return !pretty->isEmpty();
    };

    QString pretty;
    QString version;
    if (!parse(QStringLiteral("/etc/zignos-release"), &pretty, &version))
        parse(QStringLiteral("/etc/os-release"), &pretty, &version);
    m_releaseName = pretty.isEmpty() ? QStringLiteral("ZIGNOS 2026.11.24 (dev)") : pretty;
    m_versionId = version.isEmpty() ? QStringLiteral("2026.11.24") : version;
}

void Backend::buildMenus()
{
    auto add = [](QVariantList &list, const QString &value, const QString &label) {
        QVariantMap m;
        m.insert(QStringLiteral("value"), value);
        m.insert(QStringLiteral("label"), label);
        list.append(m);
    };

    add(m_timezones, QStringLiteral("Asia/Tokyo"), QStringLiteral("日本 (JST)"));
    add(m_timezones, QStringLiteral("UTC"), QStringLiteral("UTC"));
    add(m_timezones, QStringLiteral("Asia/Shanghai"), QStringLiteral("中国"));
    add(m_timezones, QStringLiteral("Asia/Seoul"), QStringLiteral("韓国"));
    add(m_timezones, QStringLiteral("Asia/Kolkata"), QStringLiteral("インド"));
    add(m_timezones, QStringLiteral("Asia/Dubai"), QStringLiteral("ドバイ"));
    add(m_timezones, QStringLiteral("Europe/London"), QStringLiteral("イギリス"));
    add(m_timezones, QStringLiteral("Europe/Berlin"), QStringLiteral("ドイツ"));
    add(m_timezones, QStringLiteral("Europe/Paris"), QStringLiteral("フランス"));
    add(m_timezones, QStringLiteral("Europe/Moscow"), QStringLiteral("ロシア"));
    add(m_timezones, QStringLiteral("America/New_York"), QStringLiteral("米国 東部"));
    add(m_timezones, QStringLiteral("America/Chicago"), QStringLiteral("米国 中部"));
    add(m_timezones, QStringLiteral("America/Denver"), QStringLiteral("米国 山岳"));
    add(m_timezones, QStringLiteral("America/Los_Angeles"), QStringLiteral("米国 西部"));
    add(m_timezones, QStringLiteral("America/Sao_Paulo"), QStringLiteral("ブラジル"));
    add(m_timezones, QStringLiteral("Africa/Johannesburg"), QStringLiteral("南アフリカ"));
    add(m_timezones, QStringLiteral("Australia/Sydney"), QStringLiteral("オーストラリア"));
    add(m_timezones, QStringLiteral("Pacific/Auckland"), QStringLiteral("ニュージーランド"));

    add(m_keymaps, QStringLiteral("us"), QStringLiteral("US English"));
    add(m_keymaps, QStringLiteral("jp106"), QStringLiteral("日本語 (106 key)"));
    add(m_keymaps, QStringLiteral("uk"), QStringLiteral("UK English"));
    add(m_keymaps, QStringLiteral("de"), QStringLiteral("German"));
    add(m_keymaps, QStringLiteral("fr"), QStringLiteral("French"));
    add(m_keymaps, QStringLiteral("es"), QStringLiteral("Spanish"));
    add(m_keymaps, QStringLiteral("it"), QStringLiteral("Italian"));
    add(m_keymaps, QStringLiteral("ru"), QStringLiteral("Russian"));
    add(m_keymaps, QStringLiteral("kr"), QStringLiteral("Korean"));
    add(m_keymaps, QStringLiteral("br"), QStringLiteral("Brazilian"));

    QStringList locales;
    QProcess locale;
    locale.start(QStringLiteral("locale"), {QStringLiteral("-a")});
    if (locale.waitForFinished(2000) && locale.exitCode() == 0) {
        const QStringList lines = QString::fromUtf8(locale.readAllStandardOutput())
                                      .split(QLatin1Char('\n'), Qt::SkipEmptyParts);
        const QRegularExpression utf8(QStringLiteral("\\.utf-?8$"),
                                      QRegularExpression::CaseInsensitiveOption);
        QSet<QString> seen;
        for (QString line : lines) {
            line = line.trimmed();
            if (!line.contains(utf8))
                continue;
            line.replace(utf8, QStringLiteral(".UTF-8"));
            if (!seen.contains(line)) {
                seen.insert(line);
                locales.append(line);
            }
        }
        locales.sort();
    }
    if (locales.isEmpty())
        locales = {QStringLiteral("en_US.UTF-8"), QStringLiteral("ja_JP.UTF-8")};
    for (const QString &l : locales) {
        QString label = l;
        if (l == QLatin1String("ja_JP.UTF-8"))
            label = QStringLiteral("日本語 (ja_JP.UTF-8)");
        else if (l == QLatin1String("en_US.UTF-8"))
            label = QStringLiteral("English (en_US.UTF-8)");
        add(m_locales, l, label);
    }
    if (locales.contains(QStringLiteral("ja_JP.UTF-8")))
        m_defaultLocale = QStringLiteral("ja_JP.UTF-8");
    else if (locales.contains(QStringLiteral("en_US.UTF-8")))
        m_defaultLocale = QStringLiteral("en_US.UTF-8");
    else
        m_defaultLocale = locales.first();
}

void Backend::startInstall(const QVariantMap &config)
{
    if (m_running)
        return;

    const QString disk = config.value(QStringLiteral("disk")).toString().trimmed();
    const QString hostname = config.value(QStringLiteral("hostname")).toString().trimmed();
    const QString user = config.value(QStringLiteral("user")).toString().trimmed();
    const QString password = config.value(QStringLiteral("password")).toString();
    const QString locale = config.value(QStringLiteral("locale")).toString().trimmed();
    const QString keymap = config.value(QStringLiteral("keymap")).toString().trimmed();
    const QString timezone = config.value(QStringLiteral("timezone")).toString().trimmed();
    const QString firmware = config.value(QStringLiteral("firmware")).toString().trimmed();

    if (!QRegularExpression(QStringLiteral("^/dev/[A-Za-z0-9/_-]+$")).match(disk).hasMatch()) {
        fail(QStringLiteral("インストール先が不正です。"));
        return;
    }
    if (!QRegularExpression(QStringLiteral("^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$"))
             .match(hostname)
             .hasMatch()) {
        fail(QStringLiteral("ホスト名が不正です。"));
        return;
    }
    if (!QRegularExpression(QStringLiteral("^[a-z0-9_-]{1,32}$")).match(user).hasMatch()
        || user == QLatin1String("root") || user == QLatin1String("live")) {
        fail(QStringLiteral("ユーザー名が不正です。"));
        return;
    }
    if (password.size() < 8 || password.contains(QLatin1Char(':'))
        || password.contains(QLatin1Char('\n'))) {
        fail(QStringLiteral("パスワードが不正です。"));
        return;
    }
    if (locale.isEmpty() || keymap.isEmpty() || timezone.isEmpty()
        || !QRegularExpression(QStringLiteral("^(auto|uefi|bios)$")).match(firmware).hasMatch()) {
        fail(QStringLiteral("地域またはファームウェアの設定が不正です。"));
        return;
    }

    m_failed = false;
    m_done = false;
    m_errorText.clear();
    m_logText.clear();
    m_phase = QStringLiteral("disk");
    m_phaseMessage = phaseText(m_phase);
    m_percent = 0;
    m_copiedBytes = 0;
    m_totalBytes = 0;
    m_runId = QUuid::createUuid().toString(QUuid::WithoutBraces);
    m_elapsed.start();
    m_running = true;
    emit statusChanged();

    if (m_demo) {
        startDemo();
        return;
    }

    const QString doas = QStandardPaths::findExecutable(QStringLiteral("doas"));
    const QString helper = QStringLiteral("/usr/sbin/zignos-gui-install");
    if (doas.isEmpty() || !QFileInfo::exists(helper)) {
        fail(QStringLiteral("doas またはインストーラ本体が見つかりません。"));
        return;
    }

    m_proc = new QProcess(this);
    m_proc->setProcessChannelMode(QProcess::SeparateChannels);
    connect(m_proc, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            fail(QStringLiteral("インストーラを起動できませんでした。"));
    });
    connect(m_proc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished), this,
            [this](int code, QProcess::ExitStatus status) {
                if (m_done || m_failed) {
                    m_running = false;
                    emit statusChanged();
                    return;
                }
                if (status == QProcess::NormalExit && code == 0) {
                    m_running = false;
                    m_done = true;
                    m_phase = QStringLiteral("done");
                    m_phaseMessage = phaseText(m_phase);
                    m_percent = 100;
                    m_copiedBytes = m_totalBytes;
                    emit statusChanged();
                    emit installFinished(true);
                } else {
                    QString detail = QString::fromUtf8(m_proc->readAllStandardError()).trimmed();
                    if (detail.isEmpty())
                        detail = QStringLiteral("終了コード %1").arg(code);
                    fail(QStringLiteral("インストールに失敗しました: ") + detail);
                }
            });

    m_proc->start(doas, {QStringLiteral("-n"), helper, QStringLiteral("--disk"), disk,
                         QStringLiteral("--run"), m_runId});
    if (!m_proc->waitForStarted(3000)) {
        fail(QStringLiteral("インストーラを起動できませんでした: ") + m_proc->errorString());
        return;
    }

    QByteArray input;
    input += "run=" + m_runId.toUtf8() + "\n";
    input += "firmware=" + firmware.toUtf8() + "\n";
    input += "hostname=" + hostname.toUtf8() + "\n";
    input += "user=" + user.toUtf8() + "\n";
    input += "password=" + password.toUtf8() + "\n";
    input += "locale=" + locale.toUtf8() + "\n";
    input += "keymap=" + keymap.toUtf8() + "\n";
    input += "timezone=" + timezone.toUtf8() + "\n";
    m_proc->write(input);
    m_proc->closeWriteChannel();
    m_pollTimer.start();
}

void Backend::startDemo()
{
    m_demoTick = 0;
    m_demoStarted = true;
    m_totalBytes = 4000000000LL;
    m_logText.clear();
    m_demoTimer.start();
    demoStep();
}

void Backend::demoStep()
{
    if (!m_running)
        return;
    const int t = m_demoTick++;
    auto line = [this](const QString &text) {
        m_logText += QTime::currentTime().toString(QStringLiteral("HH:mm:ss")) + QLatin1Char(' ')
                     + text + QLatin1Char('\n');
        if (m_logText.size() > 32000)
            m_logText = m_logText.right(32000);
    };

    if (t == 0) {
        m_phase = QStringLiteral("disk");
        m_percent = 2;
        line(QStringLiteral("== パーティションを作成: /dev/nvme0n1 (GPT)"));
    } else if (t < 4) {
        m_percent = 2 + t * 2;
        if (t == 2)
            line(QStringLiteral("== ファイルシステムを作成: mkfs.ext4"));
    } else if (t < 40) {
        m_phase = QStringLiteral("copy");
        const double f = (t - 4) / 36.0;
        m_copiedBytes = qint64(m_totalBytes * f);
        m_percent = 8 + int(67 * f);
        if (t == 4)
            line(QStringLiteral("== ランニングシステムをコピー: tar -C / -cf - ."));
    } else if (t < 46) {
        m_phase = QStringLiteral("configure");
        m_copiedBytes = m_totalBytes;
        m_percent = 80;
        if (t == 40)
            line(QStringLiteral("== Live 専用の設定を削除"));
    } else if (t < 50) {
        m_phase = QStringLiteral("boot");
        m_percent = 86;
        if (t == 46)
            line(QStringLiteral("== カーネルと initramfs をコピー"));
    } else if (t < 53) {
        m_phase = QStringLiteral("grub");
        m_percent = 92;
        if (t == 50)
            line(QStringLiteral("== GRUB をインストール"));
    } else if (t < 57) {
        m_phase = QStringLiteral("finish");
        m_percent = 97;
        if (t == 53)
            line(QStringLiteral("== 仕上げ"));
    } else {
        m_phase = QStringLiteral("done");
        m_percent = 100;
        m_copiedBytes = m_totalBytes;
        m_running = false;
        m_done = true;
        m_demoTimer.stop();
        line(QStringLiteral("== ZIGNOS-INSTALL-COMPLETE"));
        m_phaseMessage = phaseText(m_phase);
        emit statusChanged();
        emit installFinished(true);
        return;
    }
    m_phaseMessage = phaseText(m_phase);
    emit statusChanged();
}

void Backend::pollStatus()
{
    if (!m_running)
        return;

    QFile status(QString::fromLatin1(kStatusPath));
    if (status.open(QIODevice::ReadOnly)) {
        QHash<QString, QString> kv;
        while (!status.atEnd()) {
            const QString line = QString::fromUtf8(status.readLine()).trimmed();
            const int eq = line.indexOf(QLatin1Char('='));
            if (eq > 0)
                kv.insert(line.left(eq), line.mid(eq + 1));
        }
        if (kv.value(QStringLiteral("run")) == m_runId) {
            const QString phase = kv.value(QStringLiteral("phase"));
            if (!phase.isEmpty() && phase != m_phase) {
                m_phase = phase;
                m_phaseMessage = phaseText(phase);
            }
            bool ok = false;
            const int percent = kv.value(QStringLiteral("percent")).toInt(&ok);
            if (ok)
                m_percent = qBound(0, percent, 100);
            const qint64 copied = kv.value(QStringLiteral("copied")).toLongLong(&ok);
            if (ok)
                m_copiedBytes = copied;
            const qint64 total = kv.value(QStringLiteral("total")).toLongLong(&ok);
            if (ok && total > 0)
                m_totalBytes = total;
            if (kv.value(QStringLiteral("done")) == QLatin1String("1") && !m_done) {
                m_running = false;
                m_done = true;
                m_phase = QStringLiteral("done");
                m_phaseMessage = phaseText(m_phase);
                m_percent = 100;
                m_copiedBytes = m_totalBytes;
                m_pollTimer.stop();
                emit statusChanged();
                emit installFinished(true);
                return;
            }
            if ((phase == QLatin1String("failed") || !kv.value(QStringLiteral("error")).isEmpty())
                && !m_failed) {
                fail(kv.value(QStringLiteral("error"), QStringLiteral("インストールに失敗しました。")));
                return;
            }
        }
    }

    readLog();
    emit statusChanged();
}

void Backend::readLog()
{
    QFile log(QString::fromLatin1(kLogPath));
    if (!log.open(QIODevice::ReadOnly))
        return;
    const qint64 size = log.size();
    const qint64 start = qMax<qint64>(0, size - 32768);
    if (!log.seek(start))
        return;
    QByteArray data = log.readAll();
    if (start > 0) {
        const int nl = data.indexOf('\n');
        if (nl >= 0)
            data = data.mid(nl + 1);
    }
    const QString text = QString::fromUtf8(data);
    if (text != m_logText)
        m_logText = text;
}

void Backend::fail(const QString &message)
{
    if (m_failed)
        return;
    m_running = false;
    m_failed = true;
    m_done = false;
    m_phase = QStringLiteral("failed");
    m_phaseMessage = phaseText(m_phase);
    m_errorText = message;
    m_pollTimer.stop();
    if (m_proc) {
        m_proc->disconnect(this);
        if (m_proc->state() != QProcess::NotRunning) {
            m_proc->terminate();
            if (!m_proc->waitForFinished(1500))
                m_proc->kill();
        }
    }
    emit statusChanged();
    emit installFinished(false);
}

void Backend::reboot()
{
    if (m_demo) {
        QCoreApplication::quit();
        return;
    }
    const QString doas = QStandardPaths::findExecutable(QStringLiteral("doas"));
    if (doas.isEmpty()) {
        fail(QStringLiteral("doas が見つかりません。手動で再起動してください。"));
        return;
    }
    QStringList args{QStringLiteral("-n")};
    if (QFileInfo::exists(QStringLiteral("/sbin/openrc-shutdown")))
        args << QStringLiteral("/sbin/openrc-shutdown") << QStringLiteral("-r")
             << QStringLiteral("now");
    else
        args << QStringLiteral("reboot");
    QProcess::startDetached(doas, args);
}

void Backend::quitApplication()
{
    QCoreApplication::quit();
}
