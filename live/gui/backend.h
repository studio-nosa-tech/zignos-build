#pragma once

#include <QElapsedTimer>
#include <QObject>
#include <QProcess>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>

// Backend for the ZIGNOS GUI installer.  The GUI runs as the unprivileged
// live user; installing is delegated to /usr/sbin/zignos-gui-install via
// doas.  The helper publishes /run/zignos-gui/status (0644), which this
// class polls and exposes to QML.
class Backend : public QObject
{
    Q_OBJECT

    Q_PROPERTY(QVariantList disks READ disks CONSTANT)
    Q_PROPERTY(QVariantList timezones READ timezones CONSTANT)
    Q_PROPERTY(QVariantList locales READ locales CONSTANT)
    Q_PROPERTY(QVariantList keymaps READ keymaps CONSTANT)
    Q_PROPERTY(bool uefi READ uefi CONSTANT)
    Q_PROPERTY(bool grubUefi READ grubUefi CONSTANT)
    Q_PROPERTY(bool grubBios READ grubBios CONSTANT)
    Q_PROPERTY(QString ramText READ ramText CONSTANT)
    Q_PROPERTY(bool networkUp READ networkUp CONSTANT)
    Q_PROPERTY(bool onlineAvailable READ onlineAvailable NOTIFY onlineChanged)
    Q_PROPERTY(QString stage3Release READ stage3Release NOTIFY onlineChanged)
    Q_PROPERTY(qint64 stage3Size READ stage3Size NOTIFY onlineChanged)
    Q_PROPERTY(QString initialMode READ initialMode CONSTANT)
    Q_PROPERTY(QString uiLanguage READ uiLanguage CONSTANT)
    Q_PROPERTY(QVariantList videoCardOptions READ videoCardOptions CONSTANT)
    Q_PROPERTY(QString detectedVideoCards READ detectedVideoCards CONSTANT)
    Q_PROPERTY(bool networkReady READ networkReady NOTIFY networkChanged)
    Q_PROPERTY(bool networkChecking READ networkChecking NOTIFY networkChanged)
    Q_PROPERTY(QString networkError READ networkError NOTIFY networkChanged)
    Q_PROPERTY(bool wifiAvailable READ wifiAvailable CONSTANT)
    Q_PROPERTY(QVariantList wifiNetworks READ wifiNetworks NOTIFY wifiChanged)
    Q_PROPERTY(bool wifiScanning READ wifiScanning NOTIFY wifiChanged)
    Q_PROPERTY(bool wifiConnecting READ wifiConnecting NOTIFY wifiChanged)
    Q_PROPERTY(QString wifiError READ wifiError NOTIFY wifiChanged)
    Q_PROPERTY(QString defaultLocale READ defaultLocale CONSTANT)
    Q_PROPERTY(QString releaseName READ releaseName CONSTANT)
    Q_PROPERTY(QString versionId READ versionId CONSTANT)
    Q_PROPERTY(bool windowed READ windowed CONSTANT)
    Q_PROPERTY(int windowWidth READ windowWidth CONSTANT)
    Q_PROPERTY(int windowHeight READ windowHeight CONSTANT)
    Q_PROPERTY(int initialStep READ initialStep CONSTANT)
    Q_PROPERTY(bool demo READ demo CONSTANT)

    Q_PROPERTY(QString phase READ phase NOTIFY statusChanged)
    Q_PROPERTY(int percent READ percent NOTIFY statusChanged)
    Q_PROPERTY(qint64 copiedBytes READ copiedBytes NOTIFY statusChanged)
    Q_PROPERTY(qint64 totalBytes READ totalBytes NOTIFY statusChanged)
    Q_PROPERTY(QString phaseMessage READ phaseMessage NOTIFY statusChanged)
    Q_PROPERTY(QString phaseDetail READ phaseDetail NOTIFY statusChanged)
    Q_PROPERTY(QString logText READ logText NOTIFY statusChanged)
    Q_PROPERTY(int elapsed READ elapsed NOTIFY statusChanged)
    Q_PROPERTY(bool running READ running NOTIFY statusChanged)
    Q_PROPERTY(bool done READ done NOTIFY statusChanged)
    Q_PROPERTY(bool failed READ failed NOTIFY statusChanged)
    Q_PROPERTY(QString errorText READ errorText NOTIFY statusChanged)

public:
    explicit Backend(bool windowed, int windowWidth, int windowHeight,
                     int initialStep, bool demo, const QString &initialMode,
                     QObject *parent = nullptr);

    QVariantList disks() const { return m_disks; }
    QVariantList timezones() const { return m_timezones; }
    QVariantList locales() const { return m_locales; }
    QVariantList keymaps() const { return m_keymaps; }
    bool uefi() const { return m_uefi; }
    bool grubUefi() const { return m_grubUefi; }
    bool grubBios() const { return m_grubBios; }
    QString ramText() const { return m_ramText; }
    bool networkUp() const { return m_networkUp; }
    bool onlineAvailable() const { return m_onlineAvailable; }
    QString stage3Release() const { return m_stage3Release; }
    qint64 stage3Size() const { return m_stage3Size; }
    QString initialMode() const { return m_initialMode; }
    QString uiLanguage() const { return m_uiLanguage; }
    QVariantList videoCardOptions() const { return m_videoCardOptions; }
    QString detectedVideoCards() const { return m_detectedVideoCards; }
    bool networkReady() const { return m_networkReady; }
    bool networkChecking() const { return m_networkChecking; }
    QString networkError() const { return m_networkError; }
    bool wifiAvailable() const { return m_wifiAvailable; }
    QVariantList wifiNetworks() const { return m_wifiNetworks; }
    bool wifiScanning() const { return m_wifiScanning; }
    bool wifiConnecting() const { return m_wifiConnecting; }
    QString wifiError() const { return m_wifiError; }
    QString defaultLocale() const { return m_defaultLocale; }
    QString releaseName() const { return m_releaseName; }
    QString versionId() const { return m_versionId; }
    bool windowed() const { return m_windowed; }
    int windowWidth() const { return m_windowWidth; }
    int windowHeight() const { return m_windowHeight; }
    int initialStep() const { return m_initialStep; }
    bool demo() const { return m_demo; }

    QString phase() const { return m_phase; }
    int percent() const { return m_percent; }
    qint64 copiedBytes() const { return m_copiedBytes; }
    qint64 totalBytes() const { return m_totalBytes; }
    QString phaseMessage() const { return m_phaseMessage; }
    QString phaseDetail() const { return m_phaseDetail; }
    QString logText() const { return m_logText; }
    int elapsed() const;
    bool running() const { return m_running; }
    bool done() const { return m_done; }
    bool failed() const { return m_failed; }
    QString errorText() const { return m_errorText; }

    Q_INVOKABLE void startInstall(const QVariantMap &config);
    Q_INVOKABLE QString tr(const QString &text) const;
    Q_INVOKABLE void reboot();
    Q_INVOKABLE void quitApplication();
    Q_INVOKABLE void refreshNetwork();
    Q_INVOKABLE void scanWifi();
    Q_INVOKABLE void connectWifi(const QString &ssid, const QString &password);

signals:
    void statusChanged();
    void installFinished(bool ok);
    void onlineChanged();
    void networkChanged();
    void wifiChanged();

private:
    void enumerateDisks();
    void readRelease();
    void readOnlineConfig();
    void readSystemInfo();
    void buildMenus();
    QString liveDisk() const;
    void pollStatus();
    void readLog();
    void fail(const QString &message);
    void startDemo();
    void demoStep();
    void publish();
    void parseWifiOutput(const QByteArray &data);

    QVariantList m_disks;
    QVariantList m_timezones;
    QVariantList m_locales;
    QVariantList m_keymaps;
    QVariantList m_videoCardOptions;
    QString m_detectedVideoCards;
    bool m_uefi = false;
    bool m_grubUefi = false;
    bool m_grubBios = false;
    QString m_ramText;
    bool m_networkUp = false;
    bool m_networkReady = false;
    bool m_networkChecking = false;
    QString m_networkError;
    bool m_wifiAvailable = false;
    QVariantList m_wifiNetworks;
    bool m_wifiScanning = false;
    bool m_wifiConnecting = false;
    QString m_wifiError;
    bool m_onlineAvailable = false;
    QString m_stage3Release;
    QString m_stage3Url;
    QString m_stage3Sha256;
    qint64 m_stage3Size = 0;
    QString m_initialMode = QStringLiteral("offline");
    QString m_uiLanguage = QStringLiteral("ja");
    QString m_defaultLocale = QStringLiteral("en_US.UTF-8");
    QString m_releaseName;
    QString m_versionId;
    bool m_windowed = false;
    int m_windowWidth = 1100;
    int m_windowHeight = 760;
    int m_initialStep = 0;
    bool m_demo = false;

    QString m_phase = QStringLiteral("idle");
    int m_percent = 0;
    qint64 m_copiedBytes = 0;
    qint64 m_totalBytes = 0;
    QString m_phaseMessage;
    QString m_phaseDetail;
    QString m_logText;
    bool m_running = false;
    bool m_done = false;
    bool m_failed = false;
    QString m_errorText;

    QProcess *m_proc = nullptr;
    QProcess *m_netProc = nullptr;
    QProcess *m_wifiProc = nullptr;
    QTimer m_pollTimer;
    QTimer m_demoTimer;
    QElapsedTimer m_elapsed;
    QString m_runId;
    int m_demoTick = 0;
    bool m_demoStarted = false;
    qint64 m_initialUsed = -1;
};
