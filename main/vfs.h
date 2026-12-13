/*! @file
  @brief Raspberry Pi Pico向け仮想ファイルシステム（VFS）の宣言
*/
#ifndef VFS_H
#define VFS_H

#include <stdint.h>

// ファイルシステムのマウント
int vfs_mount(void);

// ファイルへのデータ書き込み
int vfs_write(const char* filename, const uint8_t* buffer, uint32_t size);

// ファイルからのデータ読み込み
int vfs_read(const char* filename, uint8_t* buffer, uint32_t size);

// ファイルサイズの取得
int vfs_stat_size(const char* filename, uint32_t* size);

// ファイルの削除
int vfs_remove(const char* filename);

// ファイルシステムのアンマウント
int vfs_unmount(void);

// ファイルシステムのリセット
int vfs_format(void);

// ファイルのCRC8チェックサム計算 [DEPRECATED] mrbwrite v1.3で削除
int vfs_crc8(const char* filename, uint8_t* _crc);

#endif // VFS_H
