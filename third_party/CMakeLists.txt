# Vendored upstream compression code (zlib 1.3.1, zlib license).
add_library(gf_zlib STATIC
    zlib/adler32.c
    zlib/compress.c
    zlib/crc32.c
    zlib/deflate.c
    zlib/infback.c
    zlib/inffast.c
    zlib/inflate.c
    zlib/inftrees.c
    zlib/trees.c
    zlib/uncompr.c
    zlib/zutil.c
)
target_include_directories(gf_zlib PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/zlib)
if(NOT WIN32)
    target_compile_definitions(gf_zlib PRIVATE HAVE_UNISTD_H)
endif()
set_target_properties(gf_zlib PROPERTIES AUTOMOC OFF AUTOUIC OFF AUTORCC OFF)

# Vendored upstream LZ4 1.10.0 (BSD-2-Clause).
add_library(gf_lz4 STATIC
    lz4/lz4.c
    lz4/lz4frame.c
    lz4/lz4hc.c
    lz4/xxhash.c
)
target_include_directories(gf_lz4 PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/lz4)
set_target_properties(gf_lz4 PROPERTIES AUTOMOC OFF AUTOUIC OFF AUTORCC OFF)
