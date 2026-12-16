#include "Lz4Codec.h"

#include <lz4.h>
#include <lz4frame.h>

#include <QByteArray>
#include <QtGlobal>

#include <climits>
#include <stdexcept>

namespace gf::extras::lz4 {

namespace {

constexpr quint32 kModernMagic = 0x184D2204u;
constexpr quint32 kLegacyMagic = 0x184C2102u;

[[noreturn]] void fail(const QString& message)
{
    throw std::runtime_error(message.toStdString());
}

quint32 readLe32(const QByteArray& data, qsizetype offset)
{
    return quint32(quint8(data.at(offset))) | (quint32(quint8(data.at(offset + 1))) << 8)
           | (quint32(quint8(data.at(offset + 2))) << 16)
           | (quint32(quint8(data.at(offset + 3))) << 24);
}

void appendLe32(QByteArray& out, quint32 value)
{
    out.append(char(value & 0xFF));
    out.append(char((value >> 8) & 0xFF));
    out.append(char((value >> 16) & 0xFF));
    out.append(char((value >> 24) & 0xFF));
}

// Raw LZ4 blocks do not carry an uncompressed size. The format's worst-case
// expansion is 255x, so allocate a bounded buffer and let the upstream decoder
// report the actual size.
QByteArray decodeBlock(const QByteArray& block, qsizetype maxOutput = 512ll * 1024 * 1024)
{
    if (block.isEmpty())
        return {};
    const qsizetype bound = qMin<qsizetype>(qsizetype(block.size()) * 255 + 64, maxOutput);
    QByteArray out(bound, Qt::Uninitialized);
    const int written = LZ4_decompress_safe(block.constData(), out.data(), int(block.size()),
                                            int(bound));
    if (written < 0)
        fail(QStringLiteral("LZ4 数据损坏（解压失败，错误码 %1）").arg(written));
    out.truncate(written);
    return out;
}

QByteArray encodeBlock(const QByteArray& data)
{
    const int bound = LZ4_compressBound(int(data.size()));
    if (bound <= 0)
        fail(QStringLiteral("LZ4 输入过大，无法压缩"));
    QByteArray out(bound, Qt::Uninitialized);
    const int written = LZ4_compress_default(data.constData(), out.data(), int(data.size()), bound);
    if (written <= 0)
        fail(QStringLiteral("LZ4 压缩失败"));
    out.truncate(written);
    return out;
}

QByteArray decodeLegacyFrame(const QByteArray& data)
{
    qsizetype position = 4;
    QByteArray out;
    while (position + 4 <= data.size()) {
        const quint32 blockSize = readLe32(data, position);
        position += 4;
        if (blockSize == 0)
            break;
        if (position + qsizetype(blockSize) > data.size())
            fail(QStringLiteral("LZ4 legacy 数据块越界"));
        out.append(decodeBlock(data.mid(position, qsizetype(blockSize)), 16ll * 1024 * 1024));
        position += blockSize;
    }
    return out;
}

QByteArray encodeLegacyFrame(const QByteArray& data)
{
    QByteArray out;
    appendLe32(out, kLegacyMagic);
    constexpr qsizetype kChunk = 64 * 1024;
    for (qsizetype position = 0; position < data.size(); position += kChunk) {
        const QByteArray block = encodeBlock(data.mid(position, kChunk));
        appendLe32(out, quint32(block.size()));
        out.append(block);
    }
    return out;
}

QByteArray decodeModernFrame(const QByteArray& data)
{
    LZ4F_dctx* context = nullptr;
    const size_t created = LZ4F_createDecompressionContext(&context, LZ4F_VERSION);
    if (LZ4F_isError(created) || !context)
        fail(QStringLiteral("LZ4 帧解码器初始化失败：%1")
                 .arg(QString::fromLatin1(LZ4F_getErrorName(created))));

    QByteArray out;
    size_t offset = 0;
    size_t hint = 1;
    char buffer[64 * 1024];
    while (true) {
        if (offset >= size_t(data.size())) {
            if (hint != 0) {
                LZ4F_freeDecompressionContext(context);
                fail(QStringLiteral("LZ4 帧数据不完整"));
            }
            break;
        }
        size_t inSize = size_t(data.size()) - offset;
        size_t outSize = sizeof(buffer);
        const size_t result = LZ4F_decompress(context, buffer, &outSize, data.constData() + offset,
                                              &inSize, nullptr);
        if (LZ4F_isError(result)) {
            const QString reason = QString::fromLatin1(LZ4F_getErrorName(result));
            LZ4F_freeDecompressionContext(context);
            fail(QStringLiteral("LZ4 帧解压失败：%1").arg(reason));
        }
        out.append(buffer, int(outSize));
        offset += inSize;
        hint = result;
        if (hint == 0)
            break;
        if (inSize == 0 && outSize == 0) {
            LZ4F_freeDecompressionContext(context);
            fail(QStringLiteral("LZ4 帧数据不完整"));
        }
    }
    LZ4F_freeDecompressionContext(context);
    return out;
}

QByteArray encodeModernFrame(const QByteArray& data)
{
    LZ4F_preferences_t preferences{};
    preferences.frameInfo.blockSizeID = LZ4F_max64KB;
    preferences.frameInfo.blockMode = LZ4F_blockIndependent;
    preferences.compressionLevel = 0;
    const size_t bound = LZ4F_compressFrameBound(size_t(data.size()), &preferences);
    QByteArray out(qsizetype(bound), Qt::Uninitialized);
    const size_t written = LZ4F_compressFrame(out.data(), bound, data.constData(), size_t(data.size()),
                                              &preferences);
    if (LZ4F_isError(written))
        fail(QStringLiteral("LZ4 帧压缩失败：%1")
                 .arg(QString::fromLatin1(LZ4F_getErrorName(written))));
    out.truncate(qsizetype(written));
    return out;
}

} // namespace

QString frameName(Frame frame)
{
    switch (frame) {
    case Frame::RawBlock:
        return QStringLiteral("raw LZ4 block");
    case Frame::Legacy:
        return QStringLiteral("legacy LZ4 frame");
    case Frame::Modern:
        return QStringLiteral("LZ4 frame");
    case Frame::Unknown:
        break;
    }
    return QStringLiteral("unknown");
}

Frame detect(const QByteArray& data)
{
    if (data.size() >= 4) {
        const quint32 magic = readLe32(data, 0);
        if (magic == kModernMagic)
            return Frame::Modern;
        if (magic == kLegacyMagic)
            return Frame::Legacy;
    }
    return data.isEmpty() ? Frame::Unknown : Frame::RawBlock;
}

QByteArray decompress(const QByteArray& data)
{
    switch (detect(data)) {
    case Frame::Modern:
        return decodeModernFrame(data);
    case Frame::Legacy:
        return decodeLegacyFrame(data);
    case Frame::RawBlock:
        return decodeBlock(data);
    case Frame::Unknown:
        break;
    }
    fail(QStringLiteral("LZ4 数据为空，无法解压"));
}

QByteArray decompressBlock(const QByteArray& block)
{
    return decodeBlock(block);
}

QByteArray compressBlock(const QByteArray& data)
{
    return encodeBlock(data);
}

QByteArray compress(const QByteArray& data, Frame frame)
{
    switch (frame) {
    case Frame::Legacy:
        return encodeLegacyFrame(data);
    case Frame::Modern:
        return encodeModernFrame(data);
    case Frame::RawBlock:
    case Frame::Unknown:
        return encodeBlock(data);
    }
    return encodeBlock(data);
}

} // namespace gf::extras::lz4
