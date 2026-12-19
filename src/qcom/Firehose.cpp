#include "Firehose.h"

#include "usb/UsbIo.h"

#include <QElapsedTimer>
#include <QRegularExpression>
#include <QString>

#include <stdexcept>

namespace gf::qcom::firehose {

namespace {

constexpr qsizetype kResponseReadChunk = 64 * 1024;

QString xmlEscape(const QString& text)
{
    QString out = text;
    out.replace(QLatin1Char('&'), QStringLiteral("&amp;"));
    out.replace(QLatin1Char('<'), QStringLiteral("&lt;"));
    out.replace(QLatin1Char('>'), QStringLiteral("&gt;"));
    out.replace(QLatin1Char('"'), QStringLiteral("&quot;"));
    return out;
}

QString xmlUnescape(const QString& text)
{
    QString out = text;
    out.replace(QStringLiteral("&quot;"), QStringLiteral("\""));
    out.replace(QStringLiteral("&apos;"), QStringLiteral("'"));
    out.replace(QStringLiteral("&lt;"), QStringLiteral("<"));
    out.replace(QStringLiteral("&gt;"), QStringLiteral(">"));
    out.replace(QStringLiteral("&#10;"), QStringLiteral("\n"));
    out.replace(QStringLiteral("&#13;"), QStringLiteral("\r"));
    out.replace(QStringLiteral("&amp;"), QStringLiteral("&"));
    return out;
}

} // namespace

QString wrapCommand(const QString& command)
{
    const QString trimmed = command.trimmed();
    if (trimmed.startsWith(QStringLiteral("<?xml")) || trimmed.startsWith(QStringLiteral("<data")))
        return trimmed;
    return QStringLiteral("<?xml version=\"1.0\" encoding=\"UTF-8\" ?><data>") + trimmed
           + QStringLiteral("</data>");
}

QString buildConfigureXml(const StorageConfig& config)
{
    return QStringLiteral(
               "<configure MemoryName=\"%1\" Verbose=\"%2\" AlwaysValidate=\"%3\" "
               "MaxPayloadSizeToTargetInBytes=\"%4\" "
               "MaxPayloadSizeToTargetInBytesSupported=\"%4\" ZlpAwareHost=\"%5\" "
               "SkipStorageInit=\"%6\" />")
        .arg(xmlEscape(config.memoryName))
        .arg(config.verbose ? 1 : 0)
        .arg(config.alwaysValidate ? 1 : 0)
        .arg(config.maxPayloadBytes)
        .arg(config.zlpAwareHost ? 1 : 0)
        .arg(config.skipStorageInit ? 1 : 0);
}

QString buildReadXml(const QString& storageType, int physicalPartition, quint64 startSector,
                     quint64 numSectors, int sectorSize)
{
    Q_UNUSED(storageType); // storage is selected by <configure MemoryName="...">
    return QStringLiteral(
               "<read SECTOR_SIZE_IN_BYTES=\"%1\" physical_partition_number=\"%2\" "
               "start_sector=\"%3\" num_partition_sectors=\"%4\" />")
        .arg(sectorSize)
        .arg(physicalPartition)
        .arg(startSector)
        .arg(numSectors);
}

QString buildProgramXml(const QString& storageType, int physicalPartition, quint64 startSector,
                        quint64 numSectors, int sectorSize, const QString& filename)
{
    Q_UNUSED(storageType);
    return QStringLiteral(
               "<program SECTOR_SIZE_IN_BYTES=\"%1\" filename=\"%2\" "
               "physical_partition_number=\"%3\" start_sector=\"%4\" "
               "num_partition_sectors=\"%5\" />")
        .arg(sectorSize)
        .arg(xmlEscape(filename))
        .arg(physicalPartition)
        .arg(startSector)
        .arg(numSectors);
}

QString buildEraseXml(const QString& storageType, int physicalPartition, quint64 startSector,
                      quint64 numSectors, int sectorSize)
{
    Q_UNUSED(storageType);
    return QStringLiteral(
               "<erase SECTOR_SIZE_IN_BYTES=\"%1\" physical_partition_number=\"%2\" "
               "start_sector=\"%3\" num_partition_sectors=\"%4\" />")
        .arg(sectorSize)
        .arg(physicalPartition)
        .arg(startSector)
        .arg(numSectors);
}

QString buildPowerXml(const QString& mode)
{
    return QStringLiteral("<power value=\"%1\" />").arg(xmlEscape(mode));
}

QString buildPatchXml(const Patch& patch)
{
    return QStringLiteral(
               "<patch SECTOR_SIZE_IN_BYTES=\"%1\" byte_offset=\"%2\" "
               "physical_partition_number=\"%3\" size_in_bytes=\"%4\" "
               "start_sector=\"%5\" value=\"0x%6\" />")
        .arg(patch.sectorSize)
        .arg(patch.byteOffset)
        .arg(patch.physicalPartition)
        .arg(patch.value.size())
        .arg(patch.startSector)
        .arg(QString::fromLatin1(patch.value.toHex()));
}

Response parseResponseXml(const QString& raw)
{
    Response response;
    response.raw = raw;
    response.received = false;

    static const QRegularExpression responsePattern(QStringLiteral("<response\\b([^>]*)>"),
                                                   QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression valuePattern(
        QStringLiteral("value\\s*=\\s*\"([^\"]*)\""), QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression logPattern(
        QStringLiteral("<log\\b[^>]*value\\s*=\\s*\"([^\"]*)\""),
        QRegularExpression::CaseInsensitiveOption);

    const auto match = responsePattern.match(raw);
    if (match.hasMatch()) {
        response.received = true;
        const auto valueMatch = valuePattern.match(match.captured(1));
        if (valueMatch.hasMatch()) {
            response.value = xmlUnescape(valueMatch.captured(1));
            response.acknowledged = response.value.compare(QStringLiteral("ACK"),
                                                           Qt::CaseInsensitive)
                                    == 0;
            response.nak = response.value.compare(QStringLiteral("NAK"), Qt::CaseInsensitive) == 0;
        }
    }

    auto logIterator = logPattern.globalMatch(raw);
    while (logIterator.hasNext()) {
        const auto logMatch = logIterator.next();
        response.logs.append(xmlUnescape(logMatch.captured(1)).trimmed());
    }

    if (response.received && !response.acknowledged && !response.nak)
        response.error = QStringLiteral("Firehose 响应没有可识别的 value 属性：%1").arg(response.raw);
    return response;
}

bool responseComplete(const QByteArray& raw)
{
    const int start = raw.indexOf("<response");
    if (start < 0)
        return false;
    const int tagEnd = raw.indexOf('>', start);
    if (tagEnd < 0)
        return false;

    int lastNonSpace = tagEnd - 1;
    while (lastNonSpace > start && (raw[lastNonSpace] == ' ' || raw[lastNonSpace] == '\t'
                                    || raw[lastNonSpace] == '\r' || raw[lastNonSpace] == '\n'))
        --lastNonSpace;
    if (raw[lastNonSpace] == '/')
        return true; // <response ... />
    return raw.indexOf("</response>", tagEnd) >= 0;
}

Client::Client(usb::IUsbTransport& transport, proto::Reporter reporter)
    : m_transport(transport), m_reporter(std::move(reporter))
{
}

QString Client::readResponseXml(int timeoutMs)
{
    QByteArray raw;
    QElapsedTimer timer;
    timer.start();
    while (true) {
        m_reporter.checkCanceled();
        const qint64 remaining = timeoutMs - timer.elapsed();
        if (remaining <= 0)
            break;
        const QByteArray chunk =
            m_transport.read(kResponseReadChunk, int(qMax<qint64>(remaining, 1)));
        if (chunk.isEmpty())
            break; // transport waited `remaining` ms and saw nothing
        raw.append(chunk);
        if (responseComplete(raw))
            break;
        if (raw.size() > 2 * 1024 * 1024)
            break; // runaway device, let the parser report a broken response
    }
    // A serial read often returns the XML response and the beginning of the
    // raw payload in the same buffer. Preserve everything after the enclosing
    // </data> so the following readExact() does not lose image bytes.
    const int responseAt = raw.indexOf("<response");
    if (responseAt >= 0) {
        const int tagEnd = raw.indexOf('>', responseAt);
        const int dataEnd = tagEnd >= 0 ? raw.indexOf("</data>", tagEnd) : -1;
        if (dataEnd >= 0) {
            const int packetEnd = dataEnd + 7;
            if (packetEnd < raw.size())
                m_rx.prepend(raw.mid(packetEnd));
            raw.truncate(packetEnd);
        }
    }
    return QString::fromUtf8(raw);
}

void Client::writeData(const QByteArray& data, int timeoutMs)
{
    constexpr qsizetype kWriteChunk = 1024 * 1024;
    for (qsizetype offset = 0; offset < data.size(); offset += kWriteChunk) {
        m_reporter.checkCanceled();
        usb::writeAll(m_transport, data.mid(offset, kWriteChunk), timeoutMs, m_reporter);
    }
}

Response Client::sendCommand(const QString& xmlCommand, int timeoutMs)
{
    const QString xml = wrapCommand(xmlCommand);
    m_reporter.debug(QStringLiteral("Firehose → %1").arg(xml));
    usb::writeAll(m_transport, xml.toUtf8(), timeoutMs, m_reporter);

    m_lastRaw = readResponseXml(timeoutMs);
    Response response = parseResponseXml(m_lastRaw);
    for (const auto& log : response.logs)
        m_reporter.debug(QStringLiteral("Firehose ← %1").arg(log));
    if (!response.received)
        response.error = QStringLiteral("设备未返回 Firehose 响应（超时或连接中断）");
    return response;
}

Response Client::configure(const StorageConfig& config, int timeoutMs)
{
    m_reporter.status(QStringLiteral("Firehose 配置存储类型 %1").arg(config.memoryName));
    return sendCommand(buildConfigureXml(config), timeoutMs);
}

Response Client::getStorageInfo(int timeoutMs)
{
    return sendCommand(QStringLiteral("<getstorageinfo physical_partition_number=\"0\" />"),
                       timeoutMs);
}

Response Client::nop(int timeoutMs)
{
    return sendCommand(QStringLiteral("<nop />"), timeoutMs);
}

QByteArray Client::readRawExact(qint64 size, int timeoutMs)
{
    QByteArray out;
    if (!m_rx.isEmpty()) {
        const qint64 take = qMin<qint64>(size, m_rx.size());
        out.append(m_rx.left(int(take)));
        m_rx.remove(0, int(take));
    }
    if (out.size() < size)
        out.append(usb::readExact(m_transport, size - out.size(), timeoutMs, m_reporter));
    return out;
}

Response Client::readSectors(const QString& storageType, int physicalPartition,
                             quint64 startSector, quint64 numSectors, int sectorSize,
                             QByteArray* out, int timeoutMs, bool trailingAck)
{
    if (sectorSize <= 0)
        throw std::runtime_error("Firehose: 扇区大小必须大于 0");
    if (numSectors == 0)
        throw std::runtime_error("Firehose: 读取扇区数不能为 0");

    m_reporter.status(QStringLiteral("Firehose 读取 %1 扇区（起始 %2，%3 字节/扇区）")
                          .arg(numSectors)
                          .arg(startSector)
                          .arg(sectorSize));
    const QString xml = wrapCommand(
        buildReadXml(storageType, physicalPartition, startSector, numSectors, sectorSize));
    m_reporter.debug(QStringLiteral("Firehose → %1").arg(xml));
    // Discard any XML/ACK bytes left in the transport or in our reassembly
    // buffer from the previous command. Otherwise a stale `<response>` can be
    // mistaken for this read's ACK and become the first bytes of the image.
    m_rx.clear();
    usb::drainInput(m_transport, 300);
    usb::writeAll(m_transport, xml.toUtf8(), timeoutMs, m_reporter);

    // Firehose <read> sends an XML ACK with rawmode="true" and then the raw
    // payload, often in the same serial/USB read as the ACK. Parse the ACK
    // ourselves so no payload byte is swallowed by readResponseXml().
    QByteArray accumulated;
    QByteArray rawPrefix;
    Response response;
    const qint64 expected = qint64(numSectors) * sectorSize;
    while (true) {
        m_reporter.checkCanceled();
        QByteArray chunk = m_rx;
        m_rx.clear();
        if (chunk.isEmpty())
            chunk = m_transport.read(64 * 1024, timeoutMs);
        if (chunk.isEmpty()) {
            response.error = QStringLiteral("Firehose 读取命令未收到 ACK");
            return response;
        }
        accumulated.append(chunk);
        const int responseAt = accumulated.indexOf("<response");
        if (responseAt < 0)
            continue;
        const int tagEnd = accumulated.indexOf('>', responseAt);
        if (tagEnd < 0)
            continue;
        // A rawmode ACK is normally just <response ... /> (optionally wrapped
        // in <data>...</data>); the raw payload follows immediately and is not
        // inside the XML. Decide from the XML structure before responseAt
        // whether a <data> wrapper is open: never scan the binary payload for
        // </data>, because firmware images can contain those bytes.
        const int dataOpenAt = accumulated.lastIndexOf("<data", responseAt);
        const int dataClosedBefore = accumulated.lastIndexOf("</data>", responseAt);
        const bool wrapped = dataOpenAt >= 0 && dataOpenAt > dataClosedBefore;

        int packetEnd = -1;
        if (wrapped) {
            // Wait for the wrapper to close; the ACK may be split right before
            // </data>, so keep reading until it arrives.
            const int dataEnd = accumulated.indexOf("</data>", tagEnd);
            if (dataEnd < 0)
                continue;
            packetEnd = dataEnd + 7;
        } else {
            int lastNonSpace = tagEnd - 1;
            while (lastNonSpace > responseAt
                   && (accumulated[lastNonSpace] == ' ' || accumulated[lastNonSpace] == '\t'
                       || accumulated[lastNonSpace] == '\r' || accumulated[lastNonSpace] == '\n')) {
                --lastNonSpace;
            }
            if (lastNonSpace >= responseAt && accumulated[lastNonSpace] == '/') {
                packetEnd = tagEnd + 1;
            } else {
                const int responseEnd = accumulated.indexOf("</response>", tagEnd);
                if (responseEnd < 0)
                    continue;
                packetEnd = responseEnd + 11;
            }
        }
        const QByteArray packet = accumulated.left(packetEnd);
        rawPrefix = accumulated.mid(packetEnd);
        response = parseResponseXml(QString::fromUtf8(packet));
        for (const auto& log : response.logs)
            m_reporter.debug(QStringLiteral("Firehose ← %1").arg(log));
        if (!response.ok())
            return response;
        break;
    }

    m_reporter.checkCanceled();
    m_rx = rawPrefix;
    QByteArray data = readRawExact(expected, timeoutMs);
    m_reporter.checkCanceled();
    // Some programmers send the XML ACK again immediately before the raw
    // payload (or leave a trailing ACK that the next read picks up). Strip any
    // complete leading XML response packet so a file never starts with `<?xml`.
    while (data.startsWith("<?xml") || data.startsWith("<data>")) {
        const int end = data.indexOf("</data>");
        if (end < 0)
            break;
        if (!data.left(end).contains("<response"))
            break;
        data.remove(0, end + 7);
    }
    if (data.size() < expected)
        data.append(usb::readExact(m_transport, expected - data.size(), timeoutMs));
    if (data.size() > expected)
        data.truncate(expected);
    if (out)
        *out = data;
    else
        m_reporter.debug(QStringLiteral("Firehose 读取数据已丢弃（%1 字节）").arg(data.size()));

    if (trailingAck) {
        const QString trailing = readResponseXml(timeoutMs);
        if (!trailing.isEmpty()) {
            const Response trailingResponse = parseResponseXml(trailing);
            response.raw += trailing;
            if (!trailingResponse.ok()) {
                response.error = trailingResponse.error.isEmpty()
                                     ? QStringLiteral("Firehose 读取尾随响应不是 ACK：%1")
                                           .arg(trailingResponse.value)
                                     : trailingResponse.error;
            }
        }
    }
    return response;
}

Response Client::programSectors(const QString& storageType, int physicalPartition,
                                quint64 startSector, const QByteArray& data, int sectorSize,
                                const QString& filename, int chunkBytes, bool ackAfterData,
                                int timeoutMs)
{
    if (sectorSize <= 0)
        throw std::runtime_error("Firehose: 扇区大小必须大于 0");
    if (data.isEmpty())
        throw std::runtime_error("Firehose: 写入数据为空");

    // The programmer always consumes whole sectors; pad the tail with zeroes.
    QByteArray padded = data;
    const int remainder = padded.size() % sectorSize;
    if (remainder != 0)
        padded.append(QByteArray(sectorSize - remainder, '\0'));

    int chunk = qMax(sectorSize, (chunkBytes / sectorSize) * sectorSize);
    if (chunk <= 0)
        chunk = sectorSize;

    const qint64 totalSectors = padded.size() / sectorSize;
    m_reporter.status(QStringLiteral("Firehose 写入 %1 字节（%2 扇区）").arg(padded.size()).arg(
        totalSectors));

    Response last;
    for (qint64 offsetSectors = 0; offsetSectors < totalSectors; offsetSectors += chunk / sectorSize) {
        m_reporter.checkCanceled();
        const qint64 sectorsThisChunk = qMin<qint64>(chunk / sectorSize, totalSectors - offsetSectors);
        const qint64 byteOffset = offsetSectors * sectorSize;
        const qint64 byteCount = sectorsThisChunk * sectorSize;

        const QString xml = buildProgramXml(storageType, physicalPartition,
                                            startSector + quint64(offsetSectors), quint64(sectorsThisChunk),
                                            sectorSize, filename);
        Response response = sendCommand(xml, timeoutMs);
        if (!response.ok())
            return response;

        writeData(padded.mid(qsizetype(byteOffset), qsizetype(byteCount)), timeoutMs);

        if (ackAfterData) {
            const QString raw = readResponseXml(timeoutMs);
            const Response dataResponse = parseResponseXml(raw);
            if (!dataResponse.received || !dataResponse.ok()) {
                Response failure = dataResponse;
                failure.error = dataResponse.error.isEmpty()
                                    ? QStringLiteral("Firehose 数据块写入后未收到 ACK（%1）")
                                          .arg(dataResponse.value)
                                    : dataResponse.error;
                return failure;
            }
            response.raw += raw;
            last = response;
        } else {
            last = response;
        }

        m_reporter.progress(int(90.0 * double(offsetSectors + sectorsThisChunk) / double(totalSectors)));
    }
    return last;
}

Response Client::eraseSectors(const QString& storageType, int physicalPartition,
                              quint64 startSector, quint64 numSectors, int sectorSize,
                              int timeoutMs)
{
    m_reporter.status(
        QStringLiteral("Firehose 擦除 %1 扇区（起始 %2）").arg(numSectors).arg(startSector));
    return sendCommand(
        buildEraseXml(storageType, physicalPartition, startSector, numSectors, sectorSize),
        timeoutMs);
}

Response Client::power(const QString& mode, int timeoutMs)
{
    m_reporter.status(QStringLiteral("Firehose 电源操作：%1").arg(mode));
    return sendCommand(buildPowerXml(mode), timeoutMs);
}

Response Client::patch(const Patch& patch, int timeoutMs)
{
    if (patch.value.isEmpty())
        throw std::runtime_error("Firehose: patch 数据为空");
    m_reporter.status(QStringLiteral("Firehose 补丁：扇区 %1 偏移 %2，%3 字节")
                          .arg(patch.startSector)
                          .arg(patch.byteOffset)
                          .arg(patch.value.size()));
    return sendCommand(buildPatchXml(patch), timeoutMs);
}

} // namespace gf::qcom::firehose
