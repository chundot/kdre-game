#ifndef KD_TYPES_H
#define KD_TYPES_H

#include <windows.h>
#include <stdint.h>

#pragma pack(push, 1)

// 256 色 RGB 调色板
typedef struct {
    uint8_t r;
    uint8_t g;
    uint8_t b;
} KD_PaletteColor;

typedef struct {
    KD_PaletteColor colors[256];
} KD_PaletteFile; // 768 字节

// TilePat 模式切片
typedef struct {
    uint16_t version;
    uint16_t patternCount;
} KD_TilePatHeader;

typedef struct {
    uint8_t flags;
    uint8_t height; // 高度 (8px 图块数)
    uint8_t width;  // 宽度 (8px 图块数)
    uint16_t tileIndices[1]; // 变长数组: width * height
} KD_TilePattern;

// 角色动作帧部件
typedef struct {
    int16_t tpIndex;  // 引用的 TilePattern 编号
    int8_t  offsetX;  // 相对原点 X 偏移
    int8_t  offsetY;  // 相对原点 Y 偏移
    int8_t  flags1;
    int8_t  flags2;
} KD_FramePart;

// 角色动作与碰撞盒
typedef struct {
    char     magic[12];    // "CharGraphic\0"
    uint8_t  version;      // 0, 1, 2
    uint16_t frameCount;
} KD_CharGraphicHeader;

typedef struct {
    uint8_t flags[5];
    uint8_t extra_v2[4];   // 仅当 version == 2
    uint8_t partCount;
    KD_FramePart parts[8]; // 最大部件数
    RECT damageBox;        // 受击判定盒
    RECT hitBox;           // 身体/攻击判定盒
} KD_CharFrame;

// 关卡地图
typedef struct {
    uint8_t tileId;
    uint8_t attr;
    uint8_t flags;
} KD_StageTile;

typedef struct {
    uint8_t width;
    uint8_t height;
    KD_StageTile tiles[1]; // 变长数组: width * height
} KD_StageMap;

#pragma pack(pop)

#endif // KD_TYPES_H
