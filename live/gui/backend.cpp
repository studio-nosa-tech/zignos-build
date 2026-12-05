#include "backend.h"

#include <algorithm>

#include <QByteArray>
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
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

bool g_english = false;
QHash<QString, QString> g_englishText;

QString T(const QString &text)
{
    if (!g_english)
        return text;
    const auto it = g_englishText.constFind(text);
    return it == g_englishText.constEnd() ? text : it.value();
}

QString detectUiLanguage()
{
    const QStringList paths = {
        QStringLiteral("/run/zignos/lang"),
        QStringLiteral("/etc/zignos-live-lang"),
    };
    for (const QString &path : paths) {
        QFile file(path);
        if (file.open(QIODevice::ReadOnly)) {
            const QString lang = QString::fromUtf8(file.readAll()).trimmed();
            if (lang == QLatin1String("en") || lang == QLatin1String("ja"))
                return lang;
        }
    }
    QString env = qEnvironmentVariable("ZIGNOS_LANG");
    if (env.isEmpty())
        env = qEnvironmentVariable("LC_ALL");
    if (env.isEmpty())
        env = qEnvironmentVariable("LANG");
    if (env.startsWith(QLatin1String("en"), Qt::CaseInsensitive))
        return QStringLiteral("en");
    return QStringLiteral("ja");
}

void loadEnglishText()
{
    QFile file(QStringLiteral(":/i18n/en.json"));
    if (!file.open(QIODevice::ReadOnly))
        return;
    const QJsonDocument doc = QJsonDocument::fromJson(file.readAll());
    const QJsonObject obj = doc.object();
    for (auto it = obj.constBegin(); it != obj.constEnd(); ++it)
        g_englishText.insert(it.key(), it.value().toString());
}

QString phaseText(const QString &phase)
{
    if (phase == QLatin1String("disk"))
        return T(QStringLiteral("ディスクの準備"));
    if (phase == QLatin1String("download"))
        return T(QStringLiteral("stage3 のダウンロード"));
    if (phase == QLatin1String("extract"))
        return T(QStringLiteral("stage3 の展開"));
    if (phase == QLatin1String("packages"))
        return T(QStringLiteral("パッケージのビルド"));
    if (phase == QLatin1String("copy"))
        return T(QStringLiteral("システムのコピー"));
    if (phase == QLatin1String("configure"))
        return T(QStringLiteral("インストール先の設定"));
    if (phase == QLatin1String("boot"))
        return T(QStringLiteral("カーネルと initramfs"));
    if (phase == QLatin1String("grub"))
        return T(QStringLiteral("ブートローダの設定"));
    if (phase == QLatin1String("finish"))
        return T(QStringLiteral("仕上げ"));
    if (phase == QLatin1String("done"))
        return T(QStringLiteral("完了"));
    if (phase == QLatin1String("failed"))
        return T(QStringLiteral("失敗"));
    return T(QStringLiteral("準備中"));
}

} // namespace

Backend::Backend(bool windowed, int windowWidth, int windowHeight,
                 int initialStep, bool demo, const QString &initialMode,
                 QObject *parent)
    : QObject(parent)
    , m_windowed(windowed)
    , m_windowWidth(windowWidth)
    , m_windowHeight(windowHeight)
    , m_initialStep(qBound(0, initialStep, 7))
    , m_demo(demo)
    , m_initialMode(initialMode == QLatin1String("online")
                        ? QStringLiteral("online")
                        : QStringLiteral("offline"))
{
    m_uiLanguage = detectUiLanguage();
    g_english = (m_uiLanguage == QLatin1String("en"));
    loadEnglishText();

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
        m_networkReady = true;
        m_wifiAvailable = true;
        m_onlineAvailable = true;
        m_stage3Release = QStringLiteral("2026.11.29");
        m_stage3Size = 1117734792LL;
        m_stage3Url = QStringLiteral("https://example.invalid/zignos-stage3.tar.xz");
        m_stage3Sha256 = QString(64, QLatin1Char('0'));
        m_detectedVideoCards = QStringLiteral("virgl");
        m_releaseName = QStringLiteral("ZIGNOS 2026.11.29 (demo)");
        m_versionId = QStringLiteral("2026.11.29");
    } else {
        enumerateDisks();
        readOnlineConfig();
        readSystemInfo();
        readRelease();
    }
    buildMenus();

    m_pollTimer.setInterval(500);
    connect(&m_pollTimer, &QTimer::timeout, this, &Backend::pollStatus);
    m_demoTimer.setInterval(120);
    connect(&m_demoTimer, &QTimer::timeout, this, &Backend::demoStep);
    if (!m_demo)
        QTimer::singleShot(0, this, &Backend::refreshNetwork);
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

        QString kind = T(QStringLiteral("ブロックデバイス"));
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

    // Pick a sensible Mesa VIDEO_CARDS default from the DRM device. The
    // software screen lets the user override it (older Intel, r600, ...).
    const QDir drm(QStringLiteral("/sys/class/drm"));
    const QStringList cards = drm.entryList({QStringLiteral("card[0-9]*")},
                                            QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name);
    for (const QString &card : cards) {
        QFile vendorFile(drm.filePath(card + QStringLiteral("/device/vendor")));
        if (!vendorFile.open(QIODevice::ReadOnly))
            continue;
        const QString vendor = QString::fromUtf8(vendorFile.readAll()).trimmed().toLower();
        if (vendor == QLatin1String("0x8086"))
            m_detectedVideoCards = QStringLiteral("iris");
        else if (vendor == QLatin1String("0x1002"))
            m_detectedVideoCards = QStringLiteral("radeonsi");
        else if (vendor == QLatin1String("0x10de"))
            m_detectedVideoCards = QStringLiteral("nouveau");
        else if (vendor == QLatin1String("0x1af4") || vendor == QLatin1String("0x1234"))
            m_detectedVideoCards = QStringLiteral("virgl");
        else if (vendor == QLatin1String("0x15ad") || vendor == QLatin1String("0x80ee"))
            m_detectedVideoCards = QStringLiteral("svga");
        if (!m_detectedVideoCards.isEmpty())
            break;
    }
    if (m_detectedVideoCards.isEmpty())
        m_detectedVideoCards = QStringLiteral("softpipe");

    m_wifiAvailable = QFileInfo(QStringLiteral("/usr/sbin/zignos-wifi-connect")).isExecutable()
                      && !QStandardPaths::findExecutable(QStringLiteral("nmcli")).isEmpty()
                      && (QFileInfo(QStringLiteral("/usr/lib/firmware/regulatory.db")).exists()
                          || QFileInfo(QStringLiteral("/lib/firmware/regulatory.db")).exists());
#endif
}

void Backend::readOnlineConfig()
{
    QFile f(QStringLiteral("/etc/zignos-online.conf"));
    if (!f.open(QIODevice::ReadOnly))
        return;
    while (!f.atEnd()) {
        const QString line = QString::fromUtf8(f.readLine()).trimmed();
        const int eq = line.indexOf(QLatin1Char('='));
        if (eq <= 0)
            continue;
        const QString key = line.left(eq);
        const QString value = line.mid(eq + 1);
        if (key == QLatin1String("ONLINE_RELEASE"))
            m_stage3Release = value;
        else if (key == QLatin1String("STAGE3_URL"))
            m_stage3Url = value;
        else if (key == QLatin1String("STAGE3_SHA256"))
            m_stage3Sha256 = value;
        else if (key == QLatin1String("STAGE3_SIZE"))
            m_stage3Size = value.toLongLong();
    }
    m_onlineAvailable = !m_stage3Release.isEmpty() && !m_stage3Url.isEmpty()
                        && m_stage3Sha256.size() == 64;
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
    parse(QStringLiteral("/etc/zignos-release"), &pretty, &version);
    if (pretty.isEmpty() || version.isEmpty()) {
        QString fallbackPretty;
        QString fallbackVersion;
        if (parse(QStringLiteral("/etc/os-release"), &fallbackPretty, &fallbackVersion)) {
            if (pretty.isEmpty())
                pretty = fallbackPretty;
            if (version.isEmpty())
                version = fallbackVersion;
        }
    }
    if (pretty.isEmpty())
        pretty = QStringLiteral("ZIGNOS (dev)");
    if (version.isEmpty())
        version = m_stage3Release.isEmpty() ? QStringLiteral("dev") : m_stage3Release;
    m_releaseName = pretty;
    m_versionId = version;
}

void Backend::buildMenus()
{
    auto add = [](QVariantList &list, const QString &value, const QString &label) {
        QVariantMap m;
        m.insert(QStringLiteral("value"), value);
        m.insert(QStringLiteral("label"), label);
        list.append(m);
    };

    add(m_timezones, QStringLiteral("Asia/Tokyo"), T(QStringLiteral("日本 (JST)")));
    add(m_timezones, QStringLiteral("UTC"), QStringLiteral("UTC"));
    add(m_timezones, QStringLiteral("Asia/Shanghai"), T(QStringLiteral("中国")));
    add(m_timezones, QStringLiteral("Asia/Seoul"), T(QStringLiteral("韓国")));
    add(m_timezones, QStringLiteral("Asia/Kolkata"), T(QStringLiteral("インド")));
    add(m_timezones, QStringLiteral("Asia/Dubai"), T(QStringLiteral("ドバイ")));
    add(m_timezones, QStringLiteral("Europe/London"), T(QStringLiteral("イギリス")));
    add(m_timezones, QStringLiteral("Europe/Berlin"), T(QStringLiteral("ドイツ")));
    add(m_timezones, QStringLiteral("Europe/Paris"), T(QStringLiteral("フランス")));
    add(m_timezones, QStringLiteral("Europe/Moscow"), T(QStringLiteral("ロシア")));
    add(m_timezones, QStringLiteral("America/New_York"), T(QStringLiteral("米国 東部")));
    add(m_timezones, QStringLiteral("America/Chicago"), T(QStringLiteral("米国 中部")));
    add(m_timezones, QStringLiteral("America/Denver"), T(QStringLiteral("米国 山岳")));
    add(m_timezones, QStringLiteral("America/Los_Angeles"), T(QStringLiteral("米国 西部")));
    add(m_timezones, QStringLiteral("America/Sao_Paulo"), T(QStringLiteral("ブラジル")));
    add(m_timezones, QStringLiteral("Africa/Johannesburg"), T(QStringLiteral("南アフリカ")));
    add(m_timezones, QStringLiteral("Australia/Sydney"), T(QStringLiteral("オーストラリア")));
    add(m_timezones, QStringLiteral("Pacific/Auckland"), T(QStringLiteral("ニュージーランド")));

    add(m_keymaps, QStringLiteral("us"), QStringLiteral("US English"));
    add(m_keymaps, QStringLiteral("jp106"), T(QStringLiteral("日本語 (106 key)")));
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
            label = T(QStringLiteral("日本語 (ja_JP.UTF-8)"));
        else if (l == QLatin1String("en_US.UTF-8"))
            label = QStringLiteral("English (en_US.UTF-8)");
        add(m_locales, l, label);
    }
    if (m_uiLanguage != QLatin1String("en")
        && locales.contains(QStringLiteral("ja_JP.UTF-8")))
        m_defaultLocale = QStringLiteral("ja_JP.UTF-8");
    else if (locales.contains(QStringLiteral("en_US.UTF-8")))
        m_defaultLocale = QStringLiteral("en_US.UTF-8");
    else if (locales.contains(QStringLiteral("ja_JP.UTF-8")))
        m_defaultLocale = QStringLiteral("ja_JP.UTF-8");
    else
        m_defaultLocale = locales.first();

    add(m_videoCardOptions, QStringLiteral("iris"),
        QStringLiteral("Intel Gen8+ (iris)"));
    add(m_videoCardOptions, QStringLiteral("crocus"),
        QStringLiteral("Intel Gen4-7 (crocus)"));
    add(m_videoCardOptions, QStringLiteral("i915"),
        QStringLiteral("Intel Gen3 (i915)"));
    add(m_videoCardOptions, QStringLiteral("radeonsi"),
        QStringLiteral("AMD GCN+ (radeonsi)"));
    add(m_videoCardOptions, QStringLiteral("r600"),
        QStringLiteral("AMD R600/R7000 (r600)"));
    add(m_videoCardOptions, QStringLiteral("nouveau"),
        QStringLiteral("NVIDIA nouveau"));
    add(m_videoCardOptions, QStringLiteral("virgl"),
        QStringLiteral("QEMU virtio-gpu (virgl)"));
    add(m_videoCardOptions, QStringLiteral("svga"),
        QStringLiteral("VMware / VirtualBox (svga)"));
    add(m_videoCardOptions, QStringLiteral("softpipe"),
        T(QStringLiteral("ソフトウェア (softpipe)")));
}

QString Backend::tr(const QString &text) const
{
    return T(text);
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
    const QString mode = config.value(QStringLiteral("mode"), QStringLiteral("offline")).toString();
    const bool plasma = config.value(QStringLiteral("plasma"), false).toBool();
    const bool kdeApps = config.value(QStringLiteral("kde_apps"), false).toBool();
    const bool tessa = config.value(QStringLiteral("tessa"), false).toBool();
    const bool flatpak = config.value(QStringLiteral("flatpak"), false).toBool();
    const bool ssh = config.value(QStringLiteral("ssh"), false).toBool();
    const bool network = config.value(QStringLiteral("network"), true).toBool();
    const bool japanese = config.value(QStringLiteral("japanese"), false).toBool();
    const QString videoCards = config.value(QStringLiteral("video_cards")).toString().trimmed();

    if (mode != QLatin1String("offline") && mode != QLatin1String("online")) {
        fail(T(QStringLiteral("インストール方法が不正です。")));
        return;
    }
    if (mode == QLatin1String("online")) {
        if (!m_onlineAvailable) {
            fail(T(QStringLiteral("オンラインインストールの情報がありません。")));
            return;
        }
        if (!m_networkReady) {
            fail(T(QStringLiteral("ネットワークに接続してから開始してください。")));
            return;
        }
        if (kdeApps && !plasma) {
            fail(T(QStringLiteral("KDE アプリには KDE Plasma が必要です。")));
            return;
        }
        if (flatpak && !plasma && !tessa) {
            fail(T(QStringLiteral("Flatpak にはデスクトップが必要です。")));
            return;
        }
        if (japanese && !plasma) {
            fail(T(QStringLiteral("日本語入力には KDE Plasma が必要です。")));
            return;
        }
        if ((plasma || tessa) && videoCards.isEmpty()) {
            fail(T(QStringLiteral("GPU を選択してください。")));
            return;
        }
    }

    if (!QRegularExpression(QStringLiteral("^/dev/[A-Za-z0-9/_-]+$")).match(disk).hasMatch()) {
        fail(T(QStringLiteral("インストール先が不正です。")));
        return;
    }
    if (!QRegularExpression(QStringLiteral("^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$"))
             .match(hostname)
             .hasMatch()) {
        fail(T(QStringLiteral("ホスト名が不正です。")));
        return;
    }
    if (!QRegularExpression(QStringLiteral("^[a-z0-9_-]{1,32}$")).match(user).hasMatch()
        || user == QLatin1String("root") || user == QLatin1String("live")) {
        fail(T(QStringLiteral("ユーザー名が不正です。")));
        return;
    }
    if (password.size() < 8 || password.contains(QLatin1Char(':'))
        || password.contains(QLatin1Char('\n'))) {
        fail(T(QStringLiteral("パスワードが不正です。")));
        return;
    }
    if (locale.isEmpty() || keymap.isEmpty() || timezone.isEmpty()
        || !QRegularExpression(QStringLiteral("^(auto|uefi|bios)$")).match(firmware).hasMatch()) {
        fail(T(QStringLiteral("地域またはファームウェアの設定が不正です。")));
        return;
    }

    m_failed = false;
    m_done = false;
    m_errorText.clear();
    m_logText.clear();
    m_phase = mode == QLatin1String("online") ? QStringLiteral("download")
                                              : QStringLiteral("disk");
    m_phaseMessage = phaseText(m_phase);
    m_phaseDetail.clear();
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
        fail(T(QStringLiteral("doas またはインストーラ本体が見つかりません。")));
        return;
    }

    m_proc = new QProcess(this);
    m_proc->setProcessChannelMode(QProcess::SeparateChannels);
    connect(m_proc, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            fail(T(QStringLiteral("インストーラを起動できませんでした。")));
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
                        detail = T(QStringLiteral("終了コード %1")).arg(code);
                    fail(T(QStringLiteral("インストールに失敗しました: ")) + detail);
                }
            });

    m_proc->start(doas, {QStringLiteral("-n"), helper, QStringLiteral("--disk"), disk,
                         QStringLiteral("--run"), m_runId});
    if (!m_proc->waitForStarted(3000)) {
        fail(T(QStringLiteral("インストーラを起動できませんでした: ")) + m_proc->errorString());
        return;
    }

    QByteArray input;
    input += "run=" + m_runId.toUtf8() + "\n";
    input += "mode=" + mode.toUtf8() + "\n";
    input += "plasma=" + QByteArray::number(plasma ? 1 : 0) + "\n";
    input += "kde_apps=" + QByteArray::number(kdeApps ? 1 : 0) + "\n";
    input += "tessa=" + QByteArray::number(tessa ? 1 : 0) + "\n";
    input += "flatpak=" + QByteArray::number(flatpak ? 1 : 0) + "\n";
    input += "ssh=" + QByteArray::number(ssh ? 1 : 0) + "\n";
    input += "network=" + QByteArray::number(network ? 1 : 0) + "\n";
    input += "japanese=" + QByteArray::number(japanese ? 1 : 0) + "\n";
    if (!videoCards.isEmpty())
        input += "video_cards=" + videoCards.toUtf8() + "\n";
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
    m_totalBytes = m_initialMode == QLatin1String("online") ? m_stage3Size
                                                           : 4000000000LL;
    m_phaseDetail.clear();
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

    if (m_initialMode == QLatin1String("online")) {
        const qint64 stageSize = m_stage3Size > 0 ? m_stage3Size : 1117734792LL;
        if (t < 10) {
            m_phase = QStringLiteral("download");
            m_percent = 2 + t;
            m_totalBytes = stageSize;
            m_copiedBytes = qint64(stageSize * (t + 1) / 10.0);
            m_phaseDetail = T(QStringLiteral("stage3 をダウンロード中…"));
            if (t == 0)
                line(T(QStringLiteral("== stage3 をダウンロード")));
        } else if (t < 15) {
            m_phase = QStringLiteral("disk");
            m_percent = 14;
            m_phaseDetail = T(QStringLiteral("ディスクを準備しています…"));
            if (t == 10)
                line(T(QStringLiteral("== パーティションを作成: /dev/nvme0n1 (GPT)")));
        } else if (t < 22) {
            m_phase = QStringLiteral("extract");
            m_percent = 18;
            m_phaseDetail = T(QStringLiteral("stage3 を展開しています…"));
            if (t == 15)
                line(T(QStringLiteral("== stage3 を展開")));
        } else if (t < 48) {
            m_phase = QStringLiteral("packages");
            const double f = (t - 22) / 26.0;
            m_totalBytes = 291;
            m_copiedBytes = qint64(291 * f);
            m_percent = 25 + int(57 * f);
            m_phaseDetail = T(QStringLiteral("パッケージをビルドしています… (%1 / 291)"))
                                .arg(m_copiedBytes);
            if (t == 22)
                line(QStringLiteral("== zpkg install linux grub plasma-meta"));
        } else if (t < 52) {
            m_phase = QStringLiteral("configure");
            m_percent = 85;
            m_phaseDetail = T(QStringLiteral("ユーザーとサービスを設定しています…"));
            if (t == 48)
                line(T(QStringLiteral("== ユーザー / サービスを設定")));
        } else if (t < 55) {
            m_phase = QStringLiteral("boot");
            m_percent = 90;
            m_phaseDetail = T(QStringLiteral("カーネルと initramfs を確認しています…"));
        } else if (t < 58) {
            m_phase = QStringLiteral("grub");
            m_percent = 95;
            m_phaseDetail = T(QStringLiteral("GRUB をインストールしています…"));
        } else if (t < 61) {
            m_phase = QStringLiteral("finish");
            m_percent = 98;
            m_phaseDetail = T(QStringLiteral("仕上げています…"));
        } else {
            m_phase = QStringLiteral("done");
            m_percent = 100;
            m_copiedBytes = m_totalBytes;
            m_running = false;
            m_done = true;
            m_demoTimer.stop();
            m_phaseDetail = T(QStringLiteral("インストールが完了しました"));
            line(QStringLiteral("== ZIGNOS-INSTALL-COMPLETE"));
            m_phaseMessage = phaseText(m_phase);
            emit statusChanged();
            emit installFinished(true);
            return;
        }
        m_phaseMessage = phaseText(m_phase);
        emit statusChanged();
        return;
    }

    if (t == 0) {
        m_phase = QStringLiteral("disk");
        m_percent = 2;
        line(T(QStringLiteral("== パーティションを作成: /dev/nvme0n1 (GPT)")));
    } else if (t < 4) {
        m_percent = 2 + t * 2;
        if (t == 2)
            line(T(QStringLiteral("== ファイルシステムを作成: mkfs.ext4")));
    } else if (t < 40) {
        m_phase = QStringLiteral("copy");
        const double f = (t - 4) / 36.0;
        m_copiedBytes = qint64(m_totalBytes * f);
        m_percent = 8 + int(67 * f);
        if (t == 4)
            line(T(QStringLiteral("== ランニングシステムをコピー: tar -C / -cf - .")));
    } else if (t < 46) {
        m_phase = QStringLiteral("configure");
        m_copiedBytes = m_totalBytes;
        m_percent = 80;
        if (t == 40)
            line(T(QStringLiteral("== Live 専用の設定を削除")));
    } else if (t < 50) {
        m_phase = QStringLiteral("boot");
        m_percent = 86;
        if (t == 46)
            line(T(QStringLiteral("== カーネルと initramfs をコピー")));
    } else if (t < 53) {
        m_phase = QStringLiteral("grub");
        m_percent = 92;
        if (t == 50)
            line(T(QStringLiteral("== GRUB をインストール")));
    } else if (t < 57) {
        m_phase = QStringLiteral("finish");
        m_percent = 97;
        if (t == 53)
            line(T(QStringLiteral("== 仕上げ")));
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
            const QString detail = kv.value(QStringLiteral("message"));
            if (!detail.isEmpty())
                m_phaseDetail = T(detail);
            if (kv.value(QStringLiteral("done")) == QLatin1String("1") && !m_done) {
                m_running = false;
                m_done = true;
                m_phase = QStringLiteral("done");
                m_phaseMessage = phaseText(m_phase);
                m_phaseDetail = T(QStringLiteral("インストールが完了しました"));
                m_percent = 100;
                m_copiedBytes = m_totalBytes;
                m_pollTimer.stop();
                emit statusChanged();
                emit installFinished(true);
                return;
            }
            if ((phase == QLatin1String("failed") || !kv.value(QStringLiteral("error")).isEmpty())
                && !m_failed) {
                fail(kv.value(QStringLiteral("error"), T(QStringLiteral("インストールに失敗しました。"))));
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

void Backend::refreshNetwork()
{
    if (m_demo) {
        m_networkReady = true;
        m_networkChecking = false;
        m_networkError.clear();
        emit networkChanged();
        return;
    }
    if (m_netProc)
        return;

    const QString curl = QStandardPaths::findExecutable(QStringLiteral("curl"));
    if (curl.isEmpty()) {
        m_networkReady = false;
        m_networkChecking = false;
        m_networkError = T(QStringLiteral("curl が見つかりません。"));
        emit networkChanged();
        return;
    }

    m_networkChecking = true;
    m_networkReady = false;
    m_networkError.clear();
    emit networkChanged();

    const QString url = m_stage3Url.isEmpty() ? QStringLiteral("https://github.com/")
                                              : m_stage3Url;
    m_netProc = new QProcess(this);
    m_netProc->setProcessChannelMode(QProcess::MergedChannels);
    connect(m_netProc, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart || !m_netProc)
            return;
        m_networkChecking = false;
        m_networkReady = false;
        m_networkError = T(QStringLiteral("ネットワーク確認を起動できませんでした。"));
        m_netProc->deleteLater();
        m_netProc = nullptr;
        emit networkChanged();
    });
    connect(m_netProc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished), this,
            [this](int code, QProcess::ExitStatus status) {
                if (!m_netProc)
                    return;
                m_networkChecking = false;
                m_networkReady = status == QProcess::NormalExit && code == 0;
                m_networkError = m_networkReady
                                     ? QString()
                                     : T(QStringLiteral("インターネットに接続できません。WiFi か有線を確認してください。"));
                m_netProc->deleteLater();
                m_netProc = nullptr;
                emit networkChanged();
            });
    m_netProc->start(curl, {QStringLiteral("-fsIL"), QStringLiteral("--max-time"),
                            QStringLiteral("8"), url});
}

void Backend::parseWifiOutput(const QByteArray &data)
{
    m_wifiNetworks.clear();
    QHash<QString, QString> cur;
    auto flush = [this, &cur]() {
        const QString ssid = cur.value(QStringLiteral("SSID")).trimmed();
        if (!ssid.isEmpty()) {
            QVariantMap ap;
            ap.insert(QStringLiteral("ssid"), ssid);
            ap.insert(QStringLiteral("signal"),
                      qBound(0, cur.value(QStringLiteral("SIGNAL")).toInt(), 100));
            QString security = cur.value(QStringLiteral("SECURITY")).trimmed();
            if (security.isEmpty() || security == QLatin1String("--"))
                security = T(QStringLiteral("オープン"));
            ap.insert(QStringLiteral("security"), security);
            const QString inUse = cur.value(QStringLiteral("IN-USE")).trimmed();
            ap.insert(QStringLiteral("active"),
                      inUse == QLatin1String("*") || inUse.compare(QLatin1String("yes"),
                                                                  Qt::CaseInsensitive) == 0);
            m_wifiNetworks.append(ap);
        }
        cur.clear();
    };

    const QStringList lines = QString::fromUtf8(data).split(QLatin1Char('\n'));
    for (const QString &raw : lines) {
        const QString line = raw.trimmed();
        if (line.isEmpty()) {
            flush();
            continue;
        }
        const int colon = line.indexOf(QLatin1Char(':'));
        if (colon <= 0)
            continue;
        const QString key = line.left(colon).trimmed();
        const QString value = line.mid(colon + 1);
        if (key == QLatin1String("IN-USE") && cur.contains(QStringLiteral("SSID")))
            flush();
        cur.insert(key, value);
    }
    flush();

    std::sort(m_wifiNetworks.begin(), m_wifiNetworks.end(),
              [](const QVariant &a, const QVariant &b) {
                  const QVariantMap am = a.toMap();
                  const QVariantMap bm = b.toMap();
                  if (am.value(QStringLiteral("active")).toBool()
                      != bm.value(QStringLiteral("active")).toBool())
                      return am.value(QStringLiteral("active")).toBool();
                  return am.value(QStringLiteral("signal")).toInt()
                         > bm.value(QStringLiteral("signal")).toInt();
              });
}

void Backend::scanWifi()
{
    if (m_wifiProc)
        return;
    if (m_demo) {
        m_wifiNetworks.clear();
        auto addDemo = [this](const QString &name, int signal) {
            QVariantMap ap;
            ap.insert(QStringLiteral("ssid"), name);
            ap.insert(QStringLiteral("signal"), signal);
            ap.insert(QStringLiteral("security"), QStringLiteral("WPA2"));
            ap.insert(QStringLiteral("active"), false);
            m_wifiNetworks.append(ap);
        };
        addDemo(QStringLiteral("ZIGNOS-Demo"), 92);
        addDemo(QStringLiteral("Guest"), 61);
        addDemo(QStringLiteral("Lab-5G"), 38);
        m_wifiError.clear();
        emit wifiChanged();
        return;
    }

    const QString doas = QStandardPaths::findExecutable(QStringLiteral("doas"));
    const QString helper = QStringLiteral("/usr/sbin/zignos-wifi-connect");
    if (doas.isEmpty() || !QFileInfo(helper).isExecutable()) {
        m_wifiError = T(QStringLiteral("WiFi ヘルパーが見つかりません。"));
        emit wifiChanged();
        return;
    }

    m_wifiScanning = true;
    m_wifiError.clear();
    emit wifiChanged();
    m_wifiProc = new QProcess(this);
    m_wifiProc->setProcessChannelMode(QProcess::SeparateChannels);
    connect(m_wifiProc, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart || !m_wifiProc)
            return;
        m_wifiScanning = false;
        m_wifiError = T(QStringLiteral("WiFi スキャンを起動できませんでした。"));
        m_wifiProc->deleteLater();
        m_wifiProc = nullptr;
        emit wifiChanged();
    });
    connect(m_wifiProc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished), this,
            [this](int code, QProcess::ExitStatus status) {
                if (!m_wifiProc)
                    return;
                m_wifiScanning = false;
                if (status == QProcess::NormalExit && code == 0) {
                    parseWifiOutput(m_wifiProc->readAllStandardOutput());
                    m_wifiError.clear();
                } else {
                    m_wifiNetworks.clear();
                    QString err = QString::fromUtf8(m_wifiProc->readAllStandardError()).trimmed();
                    if (err.isEmpty())
                        err = T(QStringLiteral("WiFi デバイスが見つかりません。"));
                    m_wifiError = err;
                }
                m_wifiProc->deleteLater();
                m_wifiProc = nullptr;
                emit wifiChanged();
            });
    m_wifiProc->start(doas, {QStringLiteral("-n"), helper, QStringLiteral("scan")});
}

void Backend::connectWifi(const QString &ssid, const QString &password)
{
    if (m_wifiProc)
        return;
    if (ssid.isEmpty() || ssid.contains(QLatin1Char('\n'))
        || password.contains(QLatin1Char('\n'))) {
        m_wifiError = T(QStringLiteral("SSID またはパスワードが不正です。"));
        emit wifiChanged();
        return;
    }
    if (m_demo) {
        m_networkReady = true;
        m_networkError.clear();
        emit networkChanged();
        return;
    }

    const QString doas = QStandardPaths::findExecutable(QStringLiteral("doas"));
    const QString helper = QStringLiteral("/usr/sbin/zignos-wifi-connect");
    if (doas.isEmpty() || !QFileInfo(helper).isExecutable()) {
        m_wifiError = T(QStringLiteral("WiFi ヘルパーが見つかりません。"));
        emit wifiChanged();
        return;
    }

    m_wifiConnecting = true;
    m_wifiError.clear();
    emit wifiChanged();
    m_wifiProc = new QProcess(this);
    m_wifiProc->setProcessChannelMode(QProcess::SeparateChannels);
    connect(m_wifiProc, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart || !m_wifiProc)
            return;
        m_wifiConnecting = false;
        m_wifiError = T(QStringLiteral("WiFi 接続を起動できませんでした。"));
        m_wifiProc->deleteLater();
        m_wifiProc = nullptr;
        emit wifiChanged();
    });
    connect(m_wifiProc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished), this,
            [this](int code, QProcess::ExitStatus status) {
                if (!m_wifiProc)
                    return;
                m_wifiConnecting = false;
                if (status == QProcess::NormalExit && code == 0) {
                    m_wifiError.clear();
                } else {
                    QString err = QString::fromUtf8(m_wifiProc->readAllStandardError()).trimmed();
                    m_wifiError = err.isEmpty()
                                      ? T(QStringLiteral("WiFi に接続できませんでした。"))
                                      : err;
                }
                m_wifiProc->deleteLater();
                m_wifiProc = nullptr;
                emit wifiChanged();
                if (status == QProcess::NormalExit && code == 0)
                    QTimer::singleShot(1500, this, &Backend::refreshNetwork);
            });
    m_wifiProc->start(doas, {QStringLiteral("-n"), helper, QStringLiteral("connect")});
    QByteArray input;
    input += "ssid=" + ssid.toUtf8() + "\n";
    input += "password=" + password.toUtf8() + "\n";
    m_wifiProc->write(input);
    m_wifiProc->closeWriteChannel();
}

void Backend::reboot()
{
    if (m_demo) {
        QCoreApplication::quit();
        return;
    }
    const QString doas = QStandardPaths::findExecutable(QStringLiteral("doas"));
    if (doas.isEmpty()) {
        fail(T(QStringLiteral("doas が見つかりません。手動で再起動してください。")));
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
