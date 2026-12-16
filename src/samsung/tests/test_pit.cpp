#include <QtTest>

#include "TestRegistry.h"
#include "samsung/Pit.h"

#include <QtEndian>

#include <QByteArray>

namespace {

void put32(QByteArray& data, int offset, quint32 value)
{
    qToLittleEndian(value, reinterpret_cast<uchar*>(data.data() + offset));
}

void putText(QByteArray& data, int offset, int length, const char* text)
{
    const QByteArray bytes(text);
    for (int i = 0; i < qMin(length, int(bytes.size())); ++i)
        data[offset + i] = bytes.at(i);
}

QByteArray samplePit(int count = 2)
{
    QByteArray data(28 + count * 132, '\0');
    put32(data, 0, 0x12349876u);
    put32(data, 4, quint32(count));
    putText(data, 8, 8, "XMF");
    putText(data, 16, 8, "CPU1");
    qToLittleEndian(quint16(2), reinterpret_cast<uchar*>(data.data() + 24));

    const auto entry = [&](int index, quint32 deviceType, quint32 startBlock, quint32 blockCount,
                           const char* name, const char* flashFile) {
        const int base = 28 + index * 132;
        put32(data, base + 0, 1); // binaryType
        put32(data, base + 4, deviceType);
        put32(data, base + 8, quint32(index + 1)); // partitionId
        put32(data, base + 20, startBlock);
        put32(data, base + 24, blockCount);
        putText(data, base + 36, 32, name);
        putText(data, base + 68, 32, flashFile);
    };
    entry(0, 2, 10, 8, "boot", "boot.img");
    if (count > 1)
        entry(1, 8, 20, 4, "system", "system.img");
    return data;
}

} // namespace

class TestPit : public QObject
{
    Q_OBJECT

private slots:
    void parsesEntriesAndSizes()
    {
        const gf::samsung::PitInfo info = gf::samsung::parsePit(samplePit());
        QVERIFY2(info.valid, qPrintable(info.error));
        QCOMPARE(info.project, QStringLiteral("XMF"));
        QCOMPARE(info.cpuBl, QStringLiteral("CPU1"));
        QCOMPARE(info.luCount, quint16(2));
        QCOMPARE(info.entries.size(), 2);
        QCOMPARE(info.entries.at(0).name, QStringLiteral("boot"));
        QCOMPARE(info.entries.at(0).flashFile, QStringLiteral("boot.img"));
        QCOMPARE(info.entries.at(0).startBlock, quint32(10));
        QCOMPARE(info.entries.at(0).blockCount, quint32(8));
        QCOMPARE(info.entries.at(0).byteSize(), quint64(8 * 512));
        QCOMPARE(info.entries.at(1).name, QStringLiteral("system"));
        QCOMPARE(info.entries.at(1).byteSize(), quint64(4 * 4096));
        QCOMPARE(gf::samsung::deviceTypeText(8), QStringLiteral("UFS"));
        QVERIFY(gf::samsung::describePit(info).contains(QStringLiteral("2 entries")));
    }

    void rejectsBadMagicAndTruncatedTable()
    {
        QByteArray badMagic = samplePit();
        badMagic[0] = 0;
        const auto bad = gf::samsung::parsePit(badMagic);
        QVERIFY(!bad.valid);
        QVERIFY(bad.error.contains(QStringLiteral("magic")));

        const auto shortData = gf::samsung::parsePit(QByteArray(8, '\0'));
        QVERIFY(!shortData.valid);
        QVERIFY(!shortData.error.isEmpty());

        QByteArray truncated = samplePit();
        truncated.truncate(truncated.size() - 8);
        const auto cut = gf::samsung::parsePit(truncated);
        QVERIFY(!cut.valid);
        QVERIFY(cut.error.contains(QStringLiteral("truncated")));
    }
};

#include "test_pit.moc"
GF_TEST_CLASS(TestPit)
