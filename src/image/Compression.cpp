#include "Compression.h"

#include <zlib.h>

#include <cstring>

namespace gf::img::compress {

namespace {

quint32 rd32le(const QByteArray& d, qsizetype at)
{
    return quint32(quint8(d.at(at))) | (quint32(quint8(d.at(at + 1))) << 8) |
           (quint32(quint8(d.at(at + 2))) << 16) | (quint32(quint8(d.at(at + 3))) << 24);
}

void append32le(QByteArray& out, quint32 v)
{
    out.append(char(v & 0xFF));
    out.append(char((v >> 8) & 0xFF));
    out.append(char((v >> 16) & 0xFF));
    out.append(char((v >> 24) & 0xFF));
}

void append32be(QByteArray& out, quint32 v)
{
    out.append(char((v >> 24) & 0xFF));
    out.append(char((v >> 16) & 0xFF));
    out.append(char((v >> 8) & 0xFF));
    out.append(char(v & 0xFF));
}
quint32 rd32be(const QByteArray& d, qsizetype at)
{
    return (quint32(quint8(d.at(at))) << 24) | (quint32(quint8(d.at(at + 1))) << 16) |
           (quint32(quint8(d.at(at + 2))) << 8) | quint32(quint8(d.at(at + 3)));
}


// ======================= LZO1X 解码 =======================================

constexpr qsizetype kM2MaxOffset = 0x0800;

} // namespace

Format detect(const QByteArray& data)
{
    if (data.size() >= 4 && quint8(data.at(0)) == 0x1F && quint8(data.at(1)) == 0x8B)
        return Format::Gzip;
    if (data.size() >= 9 && quint8(data.at(0)) == 0x89 && data.mid(1, 3) == QByteArray("LZO", 3))
        return Format::Lzop;
    if (data.size() >= 4 && quint8(data.at(0)) == 0x04 && quint8(data.at(1)) == 0x22 &&
        quint8(data.at(2)) == 0x4D && quint8(data.at(3)) == 0x18)
        return Format::Lz4;
    if (data.size() >= 6 && quint8(data.at(0)) == 0xFD && data.mid(1, 5) == QByteArray("7zXZ\0", 5))
        return Format::Lzma;
    if (data.size() >= 3 && data.left(3) == QByteArray("BZh", 3))
        return Format::Bzip2;
    if (data.size() >= 4 && data.left(4) == QByteArray("PK\x03\x04", 4))
        return Format::Zip;
    return Format::Unknown;
}

QString formatName(Format format)
{
    switch (format) {
    case Format::Gzip:
        return QStringLiteral("gzip");
    case Format::Lzop:
        return QStringLiteral("lzop (LZO1X)");
    case Format::Lz4:
        return QStringLiteral("lz4");
    case Format::Lzma:
        return QStringLiteral("xz/lzma");
    case Format::Bzip2:
        return QStringLiteral("bzip2");
    case Format::Zip:
        return QStringLiteral("zip");
    case Format::Unknown:
        break;
    }
    return QStringLiteral("未知");
}

bool isGzip(const QByteArray& data)
{
    return detect(data) == Format::Gzip;
}

bool isLzop(const QByteArray& data)
{
    return detect(data) == Format::Lzop;
}

namespace {

[[noreturn]] void zlibFail(const QString& action, int code, const char* message)
{
    QString detail = message ? QString::fromUtf8(message) : QString();
    if (detail.isEmpty())
        detail = QStringLiteral("code %1").arg(code);
    fail(QStringLiteral("%1：%2").arg(action, detail));
}

} // namespace

QByteArray deflateRaw(const QByteArray& data, int level)
{
    z_stream stream{};
    const int init = deflateInit2(&stream, qBound(0, level, 9), Z_DEFLATED, -15, 8,
                                  Z_DEFAULT_STRATEGY);
    if (init != Z_OK)
        zlibFail(QStringLiteral("deflate 初始化失败"), init, nullptr);
    stream.next_in = reinterpret_cast<Bytef*>(const_cast<char*>(data.constData()));
    stream.avail_in = uInt(data.size());
    QByteArray out;
    char buffer[64 * 1024];
    int result = Z_OK;
    do {
        stream.next_out = reinterpret_cast<Bytef*>(buffer);
        stream.avail_out = sizeof(buffer);
        result = deflate(&stream, Z_FINISH);
        if (result != Z_OK && result != Z_STREAM_END) {
            const int code = result;
            const char* message = stream.msg;
            deflateEnd(&stream);
            zlibFail(QStringLiteral("deflate 压缩失败"), code, message);
        }
        out.append(buffer, int(sizeof(buffer) - stream.avail_out));
    } while (result != Z_STREAM_END);
    deflateEnd(&stream);
    return out;
}

QByteArray inflateRaw(const QByteArray& data)
{
    z_stream stream{};
    const int init = inflateInit2(&stream, -15);
    if (init != Z_OK)
        zlibFail(QStringLiteral("inflate 初始化失败"), init, nullptr);
    stream.next_in = reinterpret_cast<Bytef*>(const_cast<char*>(data.constData()));
    stream.avail_in = uInt(data.size());
    QByteArray out;
    char buffer[64 * 1024];
    for (;;) {
        stream.next_out = reinterpret_cast<Bytef*>(buffer);
        stream.avail_out = sizeof(buffer);
        const int result = inflate(&stream, Z_NO_FLUSH);
        out.append(buffer, int(sizeof(buffer) - stream.avail_out));
        if (result == Z_STREAM_END)
            break;
        if (result != Z_OK) {
            const int code = result;
            const char* message = stream.msg;
            inflateEnd(&stream);
            zlibFail(QStringLiteral("deflate 数据解压失败"), code, message);
        }
        if (stream.avail_in == 0 && stream.avail_out != 0) {
            inflateEnd(&stream);
            fail(QStringLiteral("deflate 数据不完整"));
        }
    }
    inflateEnd(&stream);
    return out;
}

QByteArray gzipCompress(const QByteArray& data, int level)
{
    QByteArray out;
    out.append(char(0x1F));
    out.append(char(0x8B));
    out.append(char(0x08)); // CM = deflate
    out.append(char(0x00)); // FLG
    out.append(4, '\0');    // MTIME
    out.append(char(0x00)); // XFL
    out.append(char(0xFF)); // OS unknown
    out.append(deflateRaw(data, level));
    append32le(out, crc32(data));
    append32le(out, quint32(quint64(data.size()) & 0xFFFFFFFFull));
    return out;
}

QByteArray gzipDecompress(const QByteArray& data)
{
    if (data.size() < 18)
        fail(QStringLiteral("gzip 数据太短"));
    z_stream stream{};
    const int init = inflateInit2(&stream, 15 + 16);
    if (init != Z_OK)
        zlibFail(QStringLiteral("gzip 初始化失败"), init, nullptr);
    stream.next_in = reinterpret_cast<Bytef*>(const_cast<char*>(data.constData()));
    stream.avail_in = uInt(data.size());
    QByteArray out;
    out.reserve(qMax<qsizetype>(data.size() * 4, 4096));
    char buffer[64 * 1024];
    while (true) {
        for (;;) {
            stream.next_out = reinterpret_cast<Bytef*>(buffer);
            stream.avail_out = sizeof(buffer);
            const int result = inflate(&stream, Z_NO_FLUSH);
            out.append(buffer, int(sizeof(buffer) - stream.avail_out));
            if (result == Z_STREAM_END)
                break;
            if (result != Z_OK) {
                const int code = result;
                const char* message = stream.msg;
                inflateEnd(&stream);
                zlibFail(QStringLiteral("gzip 解压失败（数据可能损坏）"), code, message);
            }
            if (stream.avail_in == 0 && stream.avail_out != 0) {
                inflateEnd(&stream);
                fail(QStringLiteral("gzip 数据不完整"));
            }
        }
        if (stream.avail_in == 0)
            break;
        // Concatenated gzip members are legal (e.g. some tar.gz producers).
        // Anything else after a complete member is trailing garbage.
        const Bytef* next = stream.next_in;
        const uInt available = stream.avail_in;
        if (available < 2 || next[0] != 0x1F || next[1] != 0x8B) {
            inflateEnd(&stream);
            fail(QStringLiteral("gzip 尾部存在多余数据"));
        }
        if (inflateReset(&stream) != Z_OK) {
            inflateEnd(&stream);
            fail(QStringLiteral("gzip 多成员重置失败"));
        }
        stream.next_in = const_cast<Bytef*>(next);
        stream.avail_in = available;
    }
    inflateEnd(&stream);
    return out;
}

QByteArray lzo1xDecompress(const QByteArray& data, qsizetype expectedSize)
{
    const quint8* ip = reinterpret_cast<const quint8*>(data.constData());
    const quint8* ipEnd = ip + data.size();
    QByteArray out;
    out.reserve(expectedSize > 0 ? expectedSize : qMax<qsizetype>(data.size() * 2, 1024));

    auto need = [&](qsizetype n) {
        if (ip + n > ipEnd)
            fail(QStringLiteral("LZO 数据被截断（需要 %1 字节）").arg(n));
    };
    auto copyLiterals = [&](qsizetype n) {
        need(n);
        out.append(reinterpret_cast<const char*>(ip), n);
        ip += n;
    };
    auto copyMatch = [&](qsizetype distance, int length) {
        if (distance <= 0 || distance > out.size())
            fail(QStringLiteral("LZO 回溯距离非法：%1（已解出 %2 字节）").arg(distance).arg(out.size()));
        for (int i = 0; i < length; ++i)
            out.append(out.at(out.size() - distance));
    };

    enum class State { Start, LiteralRun, FirstLiteral, Match, MatchDone };
    State state = State::Start;
    int t = 0;
    bool haveToken = false;
    bool finished = false;
    int guard = 0;
    const int maxIterations = int(data.size()) * 8 + 1024;

    while (!finished) {
        if (++guard > maxIterations)
            fail(QStringLiteral("LZO 解码陷入循环（数据损坏）"));
        switch (state) {
        case State::Start: {
            need(1);
            t = *ip++;
            if (t > 17) {
                const int literals = t - 17;
                if (literals < 4) {
                    copyLiterals(literals);
                    need(1);
                    t = *ip++;
                    haveToken = true;
                    state = State::Match;
                } else {
                    copyLiterals(literals);
                    state = State::FirstLiteral;
                }
            } else {
                haveToken = true; // t 已读取，交给 LiteralRun 处理
                state = State::LiteralRun;
            }
            break;
        }
        case State::LiteralRun: {
            if (!haveToken) {
                need(1);
                t = *ip++;
            }
            haveToken = false;
            if (t >= 16) {
                state = State::Match;
                break;
            }
            if (t == 0) {
                int sum = 0;
                while (true) {
                    need(1);
                    if (*ip != 0)
                        break;
                    sum += 255;
                    ++ip;
                }
                need(1);
                t = sum + 15 + *ip++;
            }
            copyLiterals(qsizetype(t) + 3);
            state = State::FirstLiteral;
            break;
        }
        case State::FirstLiteral: {
            need(1);
            t = *ip++;
            if (t >= 16) {
                state = State::Match;
                break;
            }
            qsizetype mpos = out.size() - (1 + kM2MaxOffset);
            mpos -= qsizetype(t) >> 2;
            need(1);
            mpos -= qsizetype(*ip++) << 2;
            copyMatch(out.size() - mpos, 3);
            state = State::MatchDone;
            break;
        }
        case State::Match: {
            haveToken = false;
            if (t >= 64) {
                qsizetype mpos = out.size() - 1;
                mpos -= qsizetype((t >> 2) & 7);
                need(1);
                mpos -= qsizetype(*ip++) << 3;
                copyMatch(out.size() - mpos, ((t >> 5) - 1) + 2);
            } else if (t >= 32) {
                int length = t & 31;
                if (length == 0) {
                    int sum = 0;
                    while (true) {
                        need(1);
                        if (*ip != 0)
                            break;
                        sum += 255;
                        ++ip;
                    }
                    need(1);
                    length = sum + 31 + *ip++;
                }
                need(2);
                qsizetype mpos = out.size() - 1;
                mpos -= qsizetype((ip[0] >> 2) + (ip[1] << 6));
                ip += 2;
                copyMatch(out.size() - mpos, length + 2);
            } else if (t >= 16) {
                const int high = (t & 8) << 11;
                int length = t & 7;
                qsizetype mpos = out.size() - qsizetype(high);
                if (length == 0) {
                    int sum = 0;
                    while (true) {
                        need(1);
                        if (*ip != 0)
                            break;
                        sum += 255;
                        ++ip;
                    }
                    need(1);
                    length = sum + 7 + *ip++;
                }
                need(2);
                mpos -= qsizetype((ip[0] >> 2) + (ip[1] << 6));
                ip += 2;
                if (mpos == qsizetype(out.size())) {
                    finished = true;
                    break;
                }
                mpos -= 0x4000;
                copyMatch(out.size() - mpos, length + 2);
            } else {
                qsizetype mpos = out.size() - 1;
                mpos -= qsizetype(t) >> 2;
                need(1);
                mpos -= qsizetype(*ip++) << 2;
                copyMatch(out.size() - mpos, 2);
            }
            state = State::MatchDone;
            break;
        }
        case State::MatchDone: {
            const int trailer = int(ip[-2] & 3);
            if (trailer == 0) {
                state = State::LiteralRun;
            } else {
                copyLiterals(trailer);
                need(1);
                t = *ip++;
                haveToken = true;
                state = State::Match;
            }
            break;
        }
        }
    }
    if (expectedSize >= 0 && out.size() != expectedSize)
        fail(QStringLiteral("LZO 解压长度不符：期望 %1，实际 %2").arg(expectedSize).arg(out.size()));
    return out;
}

QByteArray lzo1xCompress(const QByteArray& data)
{
    QByteArray out;
    out.reserve(data.size() + 8);
    const qsizetype n = data.size();
    static const char kEof[3] = {0x11, 0x00, 0x00};
    if (n == 0) {
        out.append(kEof, 3);
        return out;
    }
    if (n <= 238) {
        out.append(char(17 + n));
        out.append(data);
        out.append(kEof, 3);
        return out;
    }
    // 长字面量段编码：[0x00][若干 0x00 扩展][末字节] + 字面量
    qsizetype rem = n - 18;
    qsizetype zeros = rem / 255;
    int last = int(rem % 255);
    if (last == 0) {
        --zeros;
        last = 255;
    }
    if (zeros < 0) {
        zeros = 0;
        last = int(n - 18);
    }
    out.append('\0');
    for (qsizetype i = 0; i < zeros; ++i)
        out.append('\0');
    out.append(char(last));
    out.append(data);
    out.append(kEof, 3);
    return out;
}

QByteArray lzopCompress(const QByteArray& data, const QString& fileName)
{
    const QByteArray name = fileName.toUtf8();
    QByteArray out;
    out.append(char(0x89));
    out.append("LZO", 3);
    out.append(char(0x00));
    out.append(char(0x0D));
    out.append(char(0x0A));
    out.append(char(0x1A));
    out.append(char(0x0A));
    const qsizetype headerStart = out.size();
    append32be(out, 0x00001030u); // version
    append32be(out, 0x00002050u); // lib version
    append32be(out, 0x00000940u); // version needed
    out.append(char(1));          // method = M_LZO1X_1
    out.append(char(5));          // level
    const quint32 flags = 0x00001003u; // F_ADLER32_D | F_ADLER32_C | F_H_CRC32
    append32be(out, flags);
    append32be(out, 0x000081A4u); // mode 0644 普通文件
    append32be(out, 0);           // mtime low
    append32be(out, 0);           // mtime high
    out.append(char(name.size()));
    out.append(name);
    append32be(out, crc32(out.mid(headerStart, out.size() - headerStart)));

    constexpr int kChunk = 256 * 1024;
    for (qsizetype offset = 0; offset < data.size(); offset += kChunk) {
        const QByteArray chunk = data.mid(offset, kChunk);
        QByteArray compressed = lzo1xCompress(chunk);
        if (compressed.size() >= chunk.size()) {
            // lzop 约定：compressed_size == uncompressed_size 表示原样存储。
            append32be(out, quint32(chunk.size()));
            append32be(out, quint32(chunk.size()));
            append32be(out, adler32(chunk));
            append32be(out, adler32(chunk));
            out.append(chunk);
        } else {
            append32be(out, quint32(chunk.size()));
            append32be(out, quint32(compressed.size()));
            append32be(out, adler32(chunk));
            append32be(out, adler32(compressed));
            out.append(compressed);
        }
    }
    append32be(out, 0);
    append32be(out, 0);
    return out;
}

QByteArray lzopDecompress(const QByteArray& data)
{
    static const unsigned char kMagic[9] = {0x89, 'L', 'Z', 'O', 0x00, 0x0D, 0x0A, 0x1A, 0x0A};
    if (data.size() < 9 || std::memcmp(data.constData(), kMagic, 9) != 0)
        fail(QStringLiteral("不是 lzop 文件（magic 不匹配）"));
    qsizetype pos = 9;
    if (pos + 24 > data.size())
        fail(QStringLiteral("lzop 文件头被截断"));
    const quint32 version = rd32be(data, pos);
    pos += 4;
    const quint32 libVersion = rd32be(data, pos);
    pos += 4;
    const quint32 versionNeeded = rd32be(data, pos);
    pos += 4;
    const quint8 method = quint8(data.at(pos++));
    const quint8 level = quint8(data.at(pos++));
    const quint32 flags = rd32be(data, pos);
    pos += 4;
    pos += 4; // mode
    pos += 4; // mtime low
    const bool hasHighMtime = version >= 0x0940u;
    if (hasHighMtime)
        pos += 4; // mtime high
    if (pos >= data.size())
        fail(QStringLiteral("lzop 文件头被截断"));
    const int nameLen = quint8(data.at(pos++));
    if (pos + nameLen + 4 > data.size())
        fail(QStringLiteral("lzop 文件名被截断"));
    pos += nameLen;
    const quint32 headerCrc = rd32be(data, pos);
    pos += 4;
    const QByteArray headerBytes = data.mid(9, pos - 4 - 9);
    const quint32 actualCrc = (flags & 0x00001000u) ? crc32(headerBytes) : adler32(headerBytes);
    if (headerCrc != actualCrc)
        fail(QStringLiteral("lzop 文件头校验失败"));
    if (method == 0 || method > 3)
        fail(QStringLiteral("lzop 压缩方法不受支持：%1").arg(method));
    Q_UNUSED(level);
    Q_UNUSED(libVersion);
    Q_UNUSED(versionNeeded);

    QByteArray out;
    while (true) {
        if (pos + 8 > data.size())
            fail(QStringLiteral("lzop 数据块头被截断"));
        const quint32 uncompressedSize = rd32be(data, pos);
        pos += 4;
        const quint32 compressedSize = rd32be(data, pos);
        pos += 4;
        if (uncompressedSize == 0)
            break;
        if (flags & 0x00000001u) { // F_ADLER32_D
            if (pos + 4 > data.size())
                fail(QStringLiteral("lzop 校验和缺失"));
            pos += 4;
        }
        if (flags & 0x00000002u) { // F_ADLER32_C
            if (pos + 4 > data.size())
                fail(QStringLiteral("lzop 压缩校验和缺失"));
            pos += 4;
        }
        if (pos + compressedSize > data.size())
            fail(QStringLiteral("lzop 数据块被截断"));
        const QByteArray block = data.mid(pos, compressedSize);
        pos += compressedSize;
        if (compressedSize == uncompressedSize) {
            out.append(block);
        } else {
            out.append(lzo1xDecompress(block, qsizetype(uncompressedSize)));
        }
    }
    return out;
}

} // namespace gf::img::compress
