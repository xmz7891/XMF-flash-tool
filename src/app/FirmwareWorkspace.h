#pragma once

#include <QObject>
#include <QVariantList>
#include <QVariantMap>
#include <atomic>
#include <memory>
#include <QString>

namespace gf {

/// Builds the partition / image tables shown by the flashing workbenches.
///
/// Nothing is listed until the user actually loads firmware or refreshes a
/// connected device: every method returns a result map and the UI shows its
/// empty state when the returned partition list is empty.
///
///   { ok: bool, error: QString, kind: QString, title: QString,
///     subtitle: QString, partitions: [ { name, sizeText, sizeBytes,
///     address, file, region, checked, detail } ] }
class FirmwareWorkspace : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool qcomBusy READ qcomBusy NOTIFY qcomBusyChanged)

public:
    explicit FirmwareWorkspace(QObject* parent = nullptr);

    /// MTK scatter.txt -> partition table.
    Q_INVOKABLE QVariantMap loadScatter(const QString& path);
    /// Spreadtrum PAC container -> image table.
    Q_INVOKABLE QVariantMap loadPac(const QString& path);
    /// Xiaomi/Redmi tgz fastboot package -> image table (tar.gz listing).
    Q_INVOKABLE QVariantMap loadMiFlashPackage(const QString& path);
    /// GPT inside a disk image -> partition table.
    Q_INVOKABLE QVariantMap loadGptImage(const QString& path);
    /// Partitions of a connected device via ADB (by-name links).
    Q_INVOKABLE QVariantMap loadAdbPartitions(const QString& serial);
    /// Partitions of a bootloader/fastboot mode device via getvar all.
    Q_INVOKABLE QVariantMap loadFastbootPartitions(const QString& serial);
    /// Parses a QFIL rawprogram XML into a partition table (offline).
    Q_INVOKABLE QVariantMap loadRawprogramXml(const QString& path);
    /// Reads the GPT of a connected Qualcomm 9008 device through Firehose.
    Q_INVOKABLE QVariantMap loadQcomPartitions(const QString& programmer,
                                               const QString& memory = QStringLiteral("ufs"));
    /// Same read, but on a worker thread. Emits qcomLog while running and
    /// qcomPartitionsFinished exactly once when it finishes. QML must use this
    /// instead of calling loadQcomPartitions directly, otherwise a slow or
    /// absent 9008 device blocks the GUI thread.
    Q_INVOKABLE void loadQcomPartitionsAsync(const QString& programmer,
                                             const QString& memory = QStringLiteral("ufs"));
    /// Requests cancellation of the running async 9008 read.
    Q_INVOKABLE void cancelQcomRead();
    bool qcomBusy() const { return m_qcomBusy; }

signals:
    void qcomBusyChanged();
    void qcomPartitionsFinished(const QVariantMap& result);
    void qcomLog(const QString& level, const QString& message);

public:
    /// Parses a Rockchip RKFW/RKAF update image into the partition table.
    Q_INVOKABLE QVariantMap loadRkFirmware(const QString& path);
    /// Parses an Allwinner IMAGEWTY (PhoenixSuit) firmware image.
    Q_INVOKABLE QVariantMap loadAwFirmware(const QString& path);

private:
    bool m_qcomBusy = false;
    std::shared_ptr<std::atomic_bool> m_qcomCancelFlag;
};

} // namespace gf
