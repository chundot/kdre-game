package kd.parsers;

/** 与 viewer/src/types.ts 对应的全量数据结构 */

typedef RGBColor = { r:Int, g:Int, b:Int, a:Int }
typedef ColorPalette = Array<RGBColor>;

typedef BMPImage = {
	width:Int,
	height:Int,
	/** 索引色像素 [y*width+x]，0..255 */
	pixels:haxe.io.Bytes,
	/** BMP 头内嵌 256 色调色板 */
	palette:Null<ColorPalette>
}

typedef TilePattern = {
	id:Int,
	flags:Int,
	/** 宽(8px 图块数) */
	width:Int,
	/** 高(8px 图块数) */
	height:Int,
	/** Body 位图图块索引 (1-based, 0=空); tile_x = id % 16, tile_y = id / 16 */
	tileIndices:Array<Int>
}

typedef FramePart = {
	tpIndex:Int,
	offsetX:Int,
	offsetY:Int,
	flags1:Int, // Flip X
	flags2:Int  // Flip Y
}

typedef HitboxRect = { left:Int, top:Int, right:Int, bottom:Int }

typedef CharGraphicFrame = {
	id:Int,
	flags:Array<Int>,
	/** flags[0]: Face/Head 模式 (0:无, 1..9:表情, >=128:受击头) */
	facePattern:Int,
	/** flags[1]: 头部相对 X 偏移 */
	headOffsetX:Int,
	/** flags[2]: 头部相对 Y 偏移 */
	headOffsetY:Int,
	/** flags[4]: 图层附着位 */
	layer:Int,
	parts:Array<FramePart>,
	damageBox:HitboxRect,
	hitBox:HitboxRect,
	/** v2 扩展: 记录 +10 持械姿势类 (0=该帧不画武器, sub_425B70 L24781) */
	poseClass:Int,
	/** v2 扩展: 记录 +11 手部 x 偏移 (左向基准像素, 右向取负, sub_4758D0 L57813) */
	handX:Int,
	/** v2 扩展: 记录 +13 手部 y 偏移 (z 向, 负=上, sub_4758F0 L57819) */
	handY:Int,
	/** v2 扩展: 记录 +15 武器插入图层号 (sub_475EB0 L58057) */
	weaponLayer:Int
}

typedef CharacterDef = {
	name:String,
	faceId:Int, headId:Int, skinId:Int, typeId:Int,
	hp:Int, punch:Int, kick:Int, thw:Int, weapon:Int, wt:Int,
	agl:Int, jmp:Int, rev:Int, def:Int,
	specials:Array<Int>
}

typedef SkinColorEntry = { index:Int, r:Int, g:Int, b:Int }

typedef ActionMapping = { actionId:Int, frameId:Int, name:String }

enum SeqCategory { CMove; CAttack; CDamage; CCoop; CSpec; CSingle; }

typedef ActionSequenceDef = {
	id:String,
	actionId:Int,
	name:String,
	category:SeqCategory,
	/** 逐 tick 展开后的帧序列 (每项 = 1 逻辑 tick, 60fps 原速) */
	frames:Array<Int>,
	fps:Int,
	loop:Bool,
	/** 可选：切换 spec_01..spec_05 或 base_00 图库 */
	typeOverride:Null<String>,
	desc:Null<String>
}

// ---- 场景 ----
typedef StageDataInfo = { id:Int, name:String, help:String }

typedef DamageFloorEntry = {
	id:Int,
	damageType:Int, seType:Int, seNo:Int,
	damageBase:Int, damageLvFactor:Int, damageLvDivisor:Int,
	/** 触发掩码 (运行时 +52, 文件 byte10): bit0=站立/倒卧每tick, bit1=撞入阻挡格, bit2/3=火花特效 */
	flags:Int,
	/** 六参数「方向*10+运算」模式字节 (文件 byte19..24 → +372,+376,+348,+352,+356,+360) */
	modes:Array<Int>,
	maxVx:Int, maxVy:Int,
	vx:Int, vy:Int, vh:Int,
	gx:Int, gy:Int, gh:Int
}

typedef StageMapCell = {
	x:Int, y:Int,
	height:Int,
	terrainType:Int,
	drawOmit:Int,
	vx:Int, vy:Int,
	slope:Int,
	flags:Int,
	frictionA:Int, frictionB:Int,
	damageFloorId:Int,
	hazardType:Int
}

typedef StageMapData = {
	version:Int,
	/** v2 文件头 byte13: 地面基线修正 (Stage+36 = 176 - 8*H + 4*byte13, sub_486189:66048) */
	headerByte13:Int,
	widthInTiles:Int,
	heightInTiles:Int,
	cells:Array<StageMapCell>,
	damageFloors:Array<DamageFloorEntry>,
	/** MapData+15: 全图格 frictionA 纯 max (sub_481F98 L63966-63972; AI 追击步长/保距半径用)。
	 *  parseMap 恒填; 测试手写数据可省 (消费侧按 50 普通地兜底)。 */
	?maxFricA:Null<Int>
}

typedef StageObjPattern = {
	id:Int,
	srcX:Int, srcY:Int,
	width:Int, height:Int,
	numPatterns:Int,
	/** EntryPat token4: 透明键调色板索引; -1=不透明 (sub_49D318 L76192) */
	transp:Int
}

typedef StageObjAnimFrame = { count:Int, patIndex:Int, durationTicks:Int }

typedef StageMoveInstruction = {
	opcode:Int,
	args:Array<Int>,
	isVar:Array<Bool>,
	targetLabel:Null<String>,
	/** `*LABEL` / `*this±n` 编译后的指令下标 (sub_485ED0) */
	?targetPC:Null<Int>,
	/** 与 args 等长：该槽来自 `*LABEL` 时记下表达式，二次扫描写回 PC */
	?argLabels:Array<Null<String>>
}

typedef StageAttackBox = {
	active:Bool,
	mode:Int,
	x1:Int, y1:Int, x2:Int, y2:Int, z1:Int, z2:Int,
	hitType:Int,
	damage:Int,
	cooldown:Int,
	/** Opcode 42 subCmd1 a3 → obj+304；非 0 时可被格挡 (pkt a3+20) */
	guardable:Bool,
	/** Opcode 42 subCmd1 a4 → obj+344；0=直读伤害，否则 4*atk/(def*a4/100) */
	defScale:Int
}

typedef StageObjInstance = {
	type:Int,
	x:Int, y:Int, z:Int,
	animName:String,
	extra:Array<Int>
}

typedef StageEtcData = {
	triggers:Array<{ tx:Int, ty:Int, targetSlot:Int }>,
	targets:Array<{ slot:Int, dx:Int, dy:Int, dz:Int, dir:Int, flightAction:Int }>
}

typedef StageObjData = {
	startPos:Int,
	startLine:Null<{ minY:Int, maxY:Int, boundZ:Int }>,
	bgmFileName:Null<String>,
	soundPath:Null<String>,
	?sounds:Array<{ id:Int, path:String }>,
	bmpPath:Null<String>,
	patterns:Array<StageObjPattern>,
	instances:Array<StageObjInstance>,
	anims:Map<String, Array<StageObjAnimFrame>>,
	?animAliases:Map<String, String>,
	?animFlips:Map<String, Bool>,
	?instructions:Array<StageMoveInstruction>,
	?labelPCs:Map<String, Int>,
	etcData:StageEtcData
}