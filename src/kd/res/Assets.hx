package kd.res;

import kd.parsers.Bmp;
import kd.parsers.CharData;
import kd.parsers.CharGraphic;
import kd.parsers.Palette;
import kd.parsers.StageData;
import kd.parsers.TilePat;
import kd.parsers.Types;

/**
 * 全局资源注册表 — 一次性加载 (等价 viewer main.ts loadAssets)
 * 全部数据与 KD/ 目录原始文件一一对应。
 */
class Assets {
	/** 随仓库提供的Stage01..13（原版sub_467BBB实盘枚举数量）。 */
	public static inline var STAGE_COUNT:Int = 13;

	// ---- 全局 ----
	public static var chars:Array<CharacterDef> = [];
	public static var skinColors:Map<Int, Array<SkinColorEntry>> = new Map();
	public static var spGraphic1:Array<ActionMapping> = []; // 美铃 Misuzu
	public static var spGraphic2:Array<ActionMapping> = []; // 双截龙 Double Dragon
	public static var palettes:Array<ColorPalette> = [];         // [0]=01p .. [12]=13p
	public static var headBmp:Null<BMPImage> = null;        // Head.bmp
	public static var faceBmp:Null<BMPImage> = null;        // Face.bmp

	// ---- 角色图库 ----
	public static var bodyBmps:Array<BMPImage> = [];        // Body01..05
	public static var baseCg:Array<CharGraphicFrame> = [];  // CharGraphic00.dat
	public static var baseTp:Array<TilePattern> = [];       // TilePat00.dat
	public static var specCg:Array<Array<CharGraphicFrame>> = []; // [0]=01..[4]=05
	public static var specTp:Array<Array<TilePattern>> = [];      // [0]=01..[4]=05

	// ---- Boss 图库 ----
	public static var misuzuBmp:Null<BMPImage> = null;
	public static var misuzuCg:Array<CharGraphicFrame> = [];
	public static var misuzuTp:Array<TilePattern> = [];
	public static var ddBmp:Null<BMPImage> = null;
	public static var ddCg:Array<CharGraphicFrame> = [];
	public static var ddTp:Array<TilePattern> = [];

	// ---- 武器 ----
	public static var weaponBmp:Null<BMPImage> = null;
	public static var itemBmp:Null<BMPImage> = null;        // Item.bmp (128×72, 16×16×32 格; KO 掉落道具贴图)
	public static var weaponCg:Array<CharGraphicFrame> = [];
	public static var weaponTp:Array<TilePattern> = [];

	// ---- 系统界面素材 (System*.bmp 等) ----
	public static var system01:h2d.Tile = null;   // 320x64 窗口皮肤 (黑底白框)
	public static var system02:h2d.Tile = null;   // 144x40 战斗 HUD (HP 条/脸图标/标签)
	public static var system02Bmp:Null<BMPImage> = null; // 原始索引图 (HUD 底框肤色组重映射用, sub_466A41)
	public static var damageFont:h2d.Tile = null; // 80x8 伤害数字 0-9
	public static var effect01:h2d.Tile = null;   // 32x152 打击火花/状态文字
	public static var system04:h2d.Tile = null;   // 40x32 KUNIO・RIKI 标志(背景平铺) + 5帧光标
	public static var system03:h2d.Tile = null;   // 72x120 READY?/FIGHT!!/WIN!! 三段呼语

	// ---- 结算/准备室 (Anteroom, sub_45DC7E/sub_45E773) ----
	public static var anteroomBmp:Null<BMPImage> = null;        // 110x78 房间背景
	public static var anteroomCg:Array<CharGraphicFrame> = [];  // 152B/帧 动作库
	public static var anteroomTp:Array<TilePattern> = [];
	public static var anteroomBodyBmp:Map<Int, Null<BMPImage>> = new Map(); // key=皮肤组+1 (1..4)
	public static var charSelBody:Null<BMPImage> = null;        // 120x24 候补身体 (5职业x24宽)
	public static var cheerGirlSelect:Null<h2d.Tile> = null;    // 80x48 队伍选人红叉与啦啦队贴图 (CheerGirl_Select.bmp)
	public static var cheerGirlFace:Null<h2d.Tile> = null;      // 224x96 啦啦队头像贴图 (CheerGirl_Face.bmp)
	public static var cheerGirlBody:Null<BMPImage> = null;      // CheerGirl_Body.bmp (KK_Result1 演出体)
	public static var cheerGirls:Array<kd.parsers.CheerGirlData.CheerGirlDef> = []; // Data/CheerGirlData.txt
	public static var pairRows:Array<kd.parsers.PairFile.PairRow> = []; // pair.txt 故事 CPU 编成 (可选, 缺失→全随机)
	public static var kkTeams:Array<kd.parsers.KkTeamFile.KkTeamRow> = []; // kk_team.txt 勝抜き预设队 (可选, 缺失→内建表)
	public static var cheerGirlPalettes:Array<ColorPalette> = [];  // [0..3] = CheerGirl_Palette01..04 (按队桶)
	public static var kkResult3Bodies:Array<Null<BMPImage>> = [null, null, null, null, null];
	public static var kkResult2:Null<h2d.Tile> = null;          // 320x240 个人表彰式绿板 (KK_Result2.bmp, 状态25 底图)
	public static var stageSelectTile:Null<h2d.Tile> = null;    // 64x32 地图选择与问号贴图 (StageSelect.bmp)
	public static var replayBin:Null<haxe.io.Bytes> = null;     // 原版实盘 Replay.bin 样本 (可选, 回归测试对照用)
	public static var replayBinTried = false;                   // 加载尝试已完成 (done 门闩)

	public static var onLoaded:Void->Void = null;
	/** 加载失败/超时回调 (参数=失败文件列表); 注册后失败时不再无限轮询白屏 */
	public static var onLoadFail:Array<String>->Void = null;
	static var startStamp = 0.0;

	/**
	 * HUD 头像底框条带 System02 (0,8,64,16) 按肤色组重映射调色板 (sub_466A41 L51757-51800):
	 * C 侧对每个上场角色的肤色组 (char+498, SkinColor.txt 条目 id) 注册一份重映射条带,
	 * 普通/双截龙/坠穴底框 (x=0/16/48) 都从该条带取; 美铃整块脸 (64,8,16,16) 只注册一份
	 * 原调色板 (句柄 dword_4B9204+0), 不随组变。Face.bmp 五官不参与重映射。
	 */
	public static function system02SkinStrip(skinId:Int):h2d.Tile {
		var bmp = system02Bmp;
		if( bmp == null ) return system02;
		var entries = skinColors.get(skinId);
		if( entries == null ) return system02;
		return kd.gfx.Bmp2Tile.get('sys02skin$skinId', bmp, Palette.applySkin(bmp.palette, entries), 0);
	}

	static function p2(s:Int):String {
		return StringTools.lpad(Std.string(s), "0", 2);
	}

	public static function loadAll() {
		startStamp = haxe.Timer.stamp();
		Kd.loadText("CharData.txt", t -> { chars = CharData.parse(t); log('CharData ${chars.length} 角色'); });
		Kd.loadText("Graphic/SkinColor.txt", t -> { skinColors = CharData.parseSkinColors(t); log('SkinColor ${Lambda.count(skinColors)} 条目'); });
		Kd.loadText("Graphic/SpCharGraphic01.txt", t -> { spGraphic1 = CharData.parseSpCharGraphic(t); log('SpCharGraphic01(Misuzu) ${spGraphic1.length} 条'); });
		Kd.loadText("Graphic/SpCharGraphic02.txt", t -> { spGraphic2 = CharData.parseSpCharGraphic(t); log('SpCharGraphic02(DD) ${spGraphic2.length} 条'); });
		// pair.txt 需排在 CharData 后 (串行队列, 名表先行) — sub_4631F8 按名 lstrcmpiA 解析
		Kd.loadText("pair.txt", t -> { pairRows = kd.parsers.PairFile.parse(t, chars); if( t != null ) log('pair.txt ${pairRows.length} 行'); }, true);

		for( i in 0...13 ) {
			var idx = i;
			Kd.load('Graphic/${p2(idx + 1)}pPalette.bin', b -> Palette.parse(b), pal -> { palettes[idx] = pal; log('调色板 ${idx + 1}p 加载'); });
		}
		Kd.load("Graphic/Head.bmp", b -> Bmp.parse(b), bmp -> { headBmp = bmp; log('Head.bmp ${bmp.width}x${bmp.height}'); });
		Kd.load("Graphic/Face.bmp", b -> Bmp.parse(b), bmp -> { faceBmp = bmp; log('Face.bmp ${bmp.width}x${bmp.height}'); });

		for( i in 0...5 ) {
			var idx = i;
			Kd.load('Graphic/Body${p2(idx + 1)}.bmp', b -> Bmp.parse(b), bmp -> { bodyBmps[idx] = bmp; log('Body${p2(idx + 1)}.bmp'); });
		}

		Kd.load("Data/CharGraphic00.dat", b -> CharGraphic.parse(b), cg -> { baseCg = cg; log('CharGraphic00.dat ${cg.length} 帧'); });
		Kd.load("Data/TilePat00.dat", b -> TilePat.parse(b), tp -> { baseTp = tp; log('TilePat00.dat ${tp.length} 模式'); });

		for( i in 0...5 ) {
			var n = i + 1;
			Kd.load('Data/CharGraphic${p2(n)}.dat', b -> CharGraphic.parse(b), cg -> { specCg[i] = cg; log('CharGraphic${p2(n)}.dat ${cg.length} 帧'); });
			Kd.load('Data/TilePat${p2(n)}.dat', b -> TilePat.parse(b), tp -> { specTp[i] = tp; log('TilePat${p2(n)}.dat ${tp.length} 模式'); });
		}

		Kd.load("Graphic/misuzu.bmp", b -> Bmp.parse(b), bmp -> { misuzuBmp = bmp; log('misuzu.bmp'); });
		Kd.load("Data/misuzu_cg.dat", b -> CharGraphic.parse(b), cg -> { misuzuCg = cg; log('misuzu_cg.dat ${cg.length} 帧'); });
		Kd.load("Data/misuzu_tp.dat", b -> TilePat.parse(b), tp -> { misuzuTp = tp; log('misuzu_tp.dat ${tp.length} 模式'); });

		Kd.load("Graphic/Double_Dragon.bmp", b -> Bmp.parse(b), bmp -> { ddBmp = bmp; log('Double_Dragon.bmp'); });
		Kd.load("Data/Double_Dragon_CG.dat", b -> CharGraphic.parse(b), cg -> { ddCg = cg; log('Double_Dragon_CG.dat ${cg.length} 帧'); });
		Kd.load("Data/Double_Dragon_TP.dat", b -> TilePat.parse(b), tp -> { ddTp = tp; log('Double_Dragon_TP.dat ${tp.length} 模式'); });

		Kd.load("Graphic/System01.bmp", b -> Bmp.parse(b), bmp -> { system01 = kd.gfx.Bmp2Tile.get("sys01", bmp, bmp.palette, -1); log('System01.bmp'); });
		Kd.load("Graphic/System02.bmp", b -> Bmp.parse(b), bmp -> {
			system02Bmp = bmp;
			system02 = kd.gfx.Bmp2Tile.get("sys02", bmp, bmp.palette, 0); log('System02.bmp');
		});
		Kd.load("Graphic/DamageFont.bmp", b -> Bmp.parse(b), bmp -> { damageFont = kd.gfx.Bmp2Tile.get("dmgfont", bmp, bmp.palette, 0); log('DamageFont.bmp'); });
		Kd.load("Graphic/Effect01.bmp", b -> Bmp.parse(b), bmp -> { effect01 = kd.gfx.Bmp2Tile.get("eff01", bmp, bmp.palette, 0); log('Effect01.bmp'); });
		Kd.load("Graphic/System04.bmp", b -> Bmp.parse(b), bmp -> { system04 = kd.gfx.Bmp2Tile.get("sys04", bmp, bmp.palette, -1); log('System04.bmp'); });
		Kd.load("Graphic/System03.bmp", b -> Bmp.parse(b), bmp -> {
			system03 = kd.gfx.Bmp2Tile.get("sys03", bmp, bmp.palette, 0);
			system03.flipY(); // BMP 底行在前: 呼语字形需垂直翻正
			log('System03.bmp');
		});

		Kd.load("Graphic/Anteroom.bmp", b -> Bmp.parse(b), bmp -> { anteroomBmp = bmp; log('Anteroom.bmp ${bmp.width}x${bmp.height}'); });
		Kd.load("Data/AnteroomCG.dat", b -> CharGraphic.parse(b), cg -> { anteroomCg = cg; log('AnteroomCG.dat ${cg.length} 帧'); });
		Kd.load("Data/AnteroomTilePat.dat", b -> TilePat.parse(b), tp -> { anteroomTp = tp; log('AnteroomTilePat.dat ${tp.length} 模式'); });
		Kd.load("Graphic/CharSelBody.bmp", b -> Bmp.parse(b), bmp -> { charSelBody = bmp; log('CharSelBody.bmp ${bmp.width}x${bmp.height}'); });
		Kd.load("Graphic/CheerGirl_Select.bmp", b -> Bmp.parse(b), bmp -> { cheerGirlSelect = kd.gfx.Bmp2Tile.get("cheergirl_sel", bmp, bmp.palette, 0); log('CheerGirl_Select.bmp'); });
		Kd.load("Graphic/CheerGirl_Face.bmp", b -> Bmp.parse(b), bmp -> { cheerGirlFace = kd.gfx.Bmp2Tile.get("cheergirl_face", bmp, bmp.palette, 0); log('CheerGirl_Face.bmp'); });
		Kd.load("Graphic/CheerGirl_Body.bmp", b -> Bmp.parse(b), bmp -> { cheerGirlBody = bmp; log('CheerGirl_Body.bmp'); });
		Kd.loadText("Data/CheerGirlData.txt", t -> { cheerGirls = kd.parsers.CheerGirlData.parse(t); log('CheerGirlData ${cheerGirls.length} 应援'); });
		// 队桶应援调色板 (C L55713: Graphic\CheerGirl_Palette%02d.bin 按队号加载, 结果演示/战斗共用)
		for( i in 0...4 ) {
			var idx = i;
			Kd.load('Graphic/CheerGirl_Palette${p2(idx + 1)}.bin', b -> Palette.parse(b), pal -> { cheerGirlPalettes[idx] = pal; log('CheerGirl_Palette${p2(idx + 1)}.bin'); });
		}
		// 状态25 表彰式背景板 (sub_4710B5 L55809 → word_4BDC60)
		Kd.load("Graphic/KK_Result2.bmp", b -> Bmp.parse(b), bmp -> { kkResult2 = kd.gfx.Bmp2Tile.get("kk_result2", bmp, bmp.palette, -1); log('KK_Result2.bmp'); });
		// KK_Result3 领奖台身体库 (C sub_471F33 L56143-56153: 5 个 Body 槽)
		for( i in 0...5 ) {
			var idx = i;
			Kd.load('Graphic/KK_Result3_Body${p2(idx + 1)}.bmp', b -> Bmp.parse(b), bmp -> { kkResult3Bodies[idx] = bmp; log('KK_Result3_Body${p2(idx + 1)}.bmp'); });
		}
		Kd.load("Graphic/StageSelect.bmp", b -> Bmp.parse(b), bmp -> { stageSelectTile = kd.gfx.Bmp2Tile.get("stageselect", bmp, bmp.palette, 0); log('StageSelect.bmp'); });
		// kk_team.txt 需排在 CharData + CheerGirlData + 调色板后 (串行队列: 名表/啦啦队名/色数 clamp 依赖)
		Kd.loadText("kk_team.txt", t -> {
			var cheerNames = [for( c in cheerGirls ) c.name];
			kkTeams = kd.parsers.KkTeamFile.parse(t, chars, cheerNames, palettes.length > 0 ? palettes.length : 13);
			if( t != null ) log('kk_team.txt ${kkTeams.length} 队');
		}, true);

		// 可选: 原版实盘回放样本 (回归测试对照; 非必须资源)
		Kd.load("Replay.bin", b -> b, b -> { replayBin = b; replayBinTried = true; if( b != null ) log('Replay.bin ${b.length}B 样本'); }, true);

		Kd.load("Graphic/Weapon.bmp", b -> Bmp.parse(b), bmp -> { weaponBmp = bmp; log('Weapon.bmp'); });
		Kd.load("Graphic/Item.bmp", b -> Bmp.parse(b), bmp -> { itemBmp = bmp; log('Item.bmp'); });
		Kd.load("Data/WeaponCG.dat", b -> CharGraphic.parse(b), cg -> { weaponCg = cg; log('WeaponCG.dat ${cg.length} 帧'); });
		Kd.load("Data/WeaponTP.dat", b -> TilePat.parse(b), tp -> { weaponTp = tp; log('WeaponTP.dat ${tp.length} 模式'); });

		// 全部排入队列后由 Kd 串行执行; 全部完成时轮询检查
		checkDone();
	}

	static var logCount = 0;
	static function log(msg:String) {
		logCount++;
		trace('[ASSETS $logCount] $msg');
	}

	static function checkDone() {
		// 期望文件数: 4 文本 + 13 调色板 + 2 bmp + 5 body + 5+5 cg + 5+5 tp + 3 misuzu + 3 dd + 3 weapon = 53
		var done = chars.length > 0 && palettes.length >= 13 && headBmp != null && faceBmp != null
			&& bodyBmps.length >= 5 && baseCg.length > 0 && baseTp.length > 0
			&& specCg.length >= 5 && specTp.length >= 5
			&& misuzuBmp != null && misuzuCg.length > 0 && ddBmp != null && ddCg.length > 0
			&& weaponBmp != null && weaponCg.length > 0 && weaponTp.length > 0
			&& system03 != null && anteroomBmp != null && anteroomCg.length > 0 && anteroomTp.length > 0
			&& charSelBody != null && replayBinTried;
		if( done ) {
			if( onLoaded != null ) {
				var cb = onLoaded;
				onLoaded = null;
				cb();
			}
			return;
		}
		// 有失败文件或整体超时 →报错收场 (404/解析失败时不再无限轮询白屏)
		if( Kd.failures.length > 0 || haxe.Timer.stamp() - startStamp > 20 ) {
			var files = Kd.failures.length > 0 ? Kd.failures.copy() : ["(20s 超时, 部分资源未就位)"];
			trace('[ASSETS] 加载失败: ${files.join(", ")}');
			if( onLoadFail != null ) {
				var cb = onLoadFail;
				onLoadFail = null;
				cb(files);
			}
			return;
		}
		haxe.Timer.delay(checkDone, 100);
	}
}
