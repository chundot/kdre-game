package kd.ui;

import kd.gfx.Bmp2Tile;
import kd.gfx.FighterSprite;
import kd.parsers.Bmp;
import kd.parsers.CharGraphic;
import kd.parsers.TilePat;
import kd.parsers.Types;
import kd.res.Kd;
import kd.res.SoundBank;

/**
 * DemoPlayer — 剧情演示脚本引擎 (KD/Demo/*.txt)，忠实复刻原版执行模型。
 *
 * 原版语义 (KD.exe.c，详见 docs/logic.md §9)：
 * - 解析器 sub_486B0E (L66336)：#INIT → LoadBmp(EntryPat 切图源, 不渲染) / EntryPat(切图块→全局CG槽,
 *   行优先, 帧id=声明序累加; transp=调色板索引透明键, -1=不透明) /
 *   LoadCharGraphic(槽0..2: Body+TP+CG 库) / LoadBackBmp / NextDemoFileName / CopyPalettes / BgmFileName；
 *   #PUT 9 列 (L66988)：layer, x*100, y*100, z, *NAME(起始命令号), dx, dy, 组号(+4, cmd18 分组标签),
 *   调色板(+85, CG 库模式)；#MOVE → 单一全局命令数组，*NAME 标签=命令行号；
 * - 执行：每逻辑 tick 每个精灵游标(+40) 执行一条命令 (sub_48A94C L68246)。
 *   关键命令: 1=帧号+等待(+44=op0,+10=op1), 3=速度分量(槽,值可多对), 8=闪屏(颜色[,矩形]),
 *   9=播WAV(资源表), 10=背景槽替换实景(sub_48941E→sub_49DA45), 11=gosub(主体重复N次, 255 计数回跳),
 *   12=锚点dx/dy, 13=瞬移(绝对坐标像素), 14=字幕打字机(speed 缺省 4t/字; \w 等待/\s 速度),
 *   15=淡入淡出标志, 16=音效(#SOUND 表, 2026-09 勘正: 非 CG 组动画), 17=goto,
 *   18=批量显隐(sub_489530: show=op0!=0||op1==2; op2<0 按组号否则 PUT 下标区间),
 *   19=清除字幕, 20=黑幕淡入(0)/淡出(1), 时长-1→8 ticks 64级(sub_4573CB),
 *   31=渐变移动(宏), 253=切场景, 254=演示结束, 255=循环(计数→gosub 返回点/回 PUT 起始命令)。
 * - 渲染 (sub_48D421 L69360)：EntryPat 模式帧 = EP0基址(demo+304) + 帧号(+44) = 全局帧 id；
 *   screenX = dx + x/100 − camX·scale/100 (无 −块宽, 2026-09 勘正)；screenY = dy + y/100 − z/100。
 *   EntryPat 绘制无镜像机制; cmd32 = 调色板单色设置 (非翻转)。
 *   dx/dy (+140/+144) 与 PUT/瞬移 (cmd12) 均为像素直置；x/y (+104/+108) 为 1/100 单位 (PUT ×100)。
 *   camX/camY (+7/+9) 默认 0, cmd34 显式设置 (sub_486947: clamp(target-160, 0, 图宽-320))。
 * - 字幕：cmd14 从 #STRING 表按序号取文本送底部 (16,200) 黑底窗口；0-9 是资源行 (wav/bmp)。
 * - 结束：cmd254 → 状态转出；确认键跳过 (sub_476DC7(0,0) L45373)。
 */
class DemoPlayer extends h2d.Object {
	static inline var VAR_REF:Int = 1000000;

	// ---- 脚本数据 ----
	var scriptName:String;
	var bgPath:String = null;
	var backBmpPaths:Array<String> = [];
	var cgLibs:Array<Null<{ body:BMPImage, tp:Array<TilePattern>, cg:Array<CharGraphicFrame>, face:BMPImage, flag:Int }>> = [];
	var entryPats:Array<{ x:Int, y:Int, w:Int, h:Int, transp:Int, num:Int, base:Int }> = [];
	var puts:Array<PutDef> = [];
	var labels:Map<String, Int> = new Map();
	var cmds:Array<Array<Int>> = [];        // 全局命令流 (每条 = opcode + 操作数)
	var strings:Array<String> = [];         // #STRING 表 (0..9 资源行, >=10 台词)
	var resNames:Array<String> = [];        // #STRING 0-9 资源行路径
	var soundNames:Array<String> = [];      // #SOUND 表 (id → wav 路径, cmd16 用)
	var nextDemo:String = null;
	var bgmName:String = null;

	// ---- 运行时精灵 ----
	var actors:Array<Actor> = [];
	var camX:Float = 0; // cmd34 显式设置 (sub_486947), 默认 0
	var camY:Float = 0;
	// cmd15 字幕窗使能 (demo+1292, sub_48E0D0): 0 → 窗体隐藏且打字机暂停
	var winEnable:Int = 1;
	// cmd20 arg2: 非 0 → 白幕渐变 (默认黑)
	var fadeColor:Int = 0;
	// cmd39 BGM 渐变 (sub_440CD0): mode1=淡出 mode2=淡入, 按 ticks 线性调 bgmChannel.volume
	var bgmFadeMode = 0; var bgmFadeTotal = 0; var bgmFadeLeft = 0;
	// 调色板对象槽 (sub_4A0B26 作用的 4952720 段): 资源按 #INIT 声明序注册; CopyPalettes 克隆, cmd32 改写
	var demoPals:Array<ColorPalette> = [];
	var palVer:Array<Int> = [];               // 槽版本号 — cmd32 写入后重建引用贴图
	var palDecls:Array<{ op:String, a:Int, b:Int }> = []; // 声明序: "cg"|"bg"|"back"|"copy"
	var bgPal:ColorPalette = null;
	var backPals:Array<ColorPalette> = [];
	var patSourceBmp:BMPImage = null;         // LoadBmp 原图 (cmd32 改写调色板后重建 tile 用)
	var bgPalSlot:Int = -1;                   // LoadBmp 调色板注册到的槽号
	var bgPalVerUsed:Int = -1;                // 已渲染所用槽版本
	// cmd27 特效槽 (sub_4561A5 分配 → sub_4419F6 tick / sub_441DB3 渲染): 32×36B 槽池同构
	var fxs:Array<{ x:Float, y:Float, type:Int, age:Int, param:Int }> = [];
	var fxRoot:h2d.Object;
	var fxTick = 0;
	var shadowG:h2d.Graphics;                 // cmd28 影子层 (精灵之下)
	var dialogOn = false;                     // 字幕内容标志 (cmd14/19); 可见性 = dialogOn && winEnable
	var backBmps:Array<h2d.Bitmap> = [];
	// EntryPat 全局帧表: 帧 id = 声明序累加 (cmd1 帧号即全局 id), op = 切片源 tile
	var frames:Array<{ x:Int, y:Int, w:Int, h:Int, op:h2d.Tile }> = [];
	// 空白背景槽 (sub_49CB92 320x240) / cmd8 闪屏层 / cmd20 黑幕
	var base:h2d.Bitmap;
	var flashG:h2d.Graphics;
	var fadeB:h2d.Bitmap;
	var fadeMode:Int = 0;
	var fadeTotal:Int = 0;
	var fadeLeft:Int = 0;

	// ---- 字幕窗口 (sub_47F211 打字机: 每 speed tick 一字, \w[N]/\./\| 额外等待; KFont 8x8 点阵) ----
	var dialog:h2d.Object;
	var dialogContainer:h2d.Object;
	var dialogTimer:Int = 0;
	var dialogQueue:Array<DialogToken> = [];
	var dialogSpeed:Int = 4;
	var dialogCountdown:Int = 0;

	// ---- 状态 ----
	var finished = false;
	var finishRequested = false;
	var startRequested = false;
	public var onDone:Void->Void = null;
	public var onNextDemo:String->Void = null;
	/** 链式装载时保留请求原名，按C43994–43997清除新脚本同名自链。 */
	public var chainEntryName:Null<String> = null;
	/** 1P配置A跳过；结果演示由宿主驱动节奏时关闭此入口。 */
	public var allowSkip:Bool = true;
	/** 原版 dword_4B9AEC 起的共享 v0..v8 变量 (9 槽)；多个 actor 与连续故事演示共用。 */
	public var demoVars:Array<Int>;
	var pendingLoads = 0;
	var started = false;

	public function new(scriptName:String, ?vars:Array<Int>, ?parent:h2d.Object) {
		super(parent);
		this.scriptName = scriptName;
		demoVars = vars == null ? [for( i in 0...9 ) 0] : vars;
		while( demoVars.length < 9 ) demoVars.push(0); // dword_4B9AEC 起共享 v0..v8 共 9 槽
	}

	public function loadAndStart() {
		trace('[DEMO] 加载脚本 $scriptName');
		Kd.loadText('Demo/$scriptName.txt', t -> {
			if( t == null ) {
				trace('[DEMO] 脚本不存在: $scriptName');
				if( onDone != null ) onDone();
				return;
			}
			parse(t);
			trace('[DEMO] 解析: bg=$bgPath EntryPat=${entryPats.length} PUT=${puts.length} cmds=${cmds.length} 标签=${Lambda.count(labels)} 台词=${stringLinesCount()}');
			loadAssets();
		});
	}

	function stringLinesCount():Int {
		var n = 0;
		for( s in strings ) if( s != null ) n++;
		return n;
	}

	// ================= 宿主外部驱动 (结果演示: 状态机按名次/奖项命令 actor) =================

	public var actorCount(get, never):Int;
	function get_actorCount():Int return actors.length;

	/** C sub_48DC0D + 预扫标签 (+11404..): 命令第 idx 个 PUT actor 跳到脚本标签 *name。
	 *  清 wait/gosub, 不动 loopTarget (越界回绕仍回 PUT 起始)。 */
	public function commandLabel(objIdx:Int, name:String):Bool {
		if( objIdx < 0 || objIdx >= actors.length ) return false;
		if( StringTools.startsWith(name, "*") ) name = name.substr(1); // 标签表键不含 *
		var ip = labels.exists(name) ? labels.get(name) : -1;
		if( ip < 0 ) return false;
		jumpActor(actors[objIdx], ip);
		return true;
	}

	/** C sub_48DC0D: actor+40=pc, +148/+152=0 — 清 gosub 计数与限时, 回主体流。 */
	function jumpActor(a:Actor, pc:Int) {
		a.cur = pc; a.wait = 0;
		a.gosubCount = 0; a.gosubTicks = 0;
		a.frozen = false; a.hidden = false;
	}

	/** cmd25 (sub_489629): first..last 演员跳 pc; first==-1 → 组号==last 的全部。 */
	function jumpActorRange(first:Int, last:Int, pc:Int) {
		if( first == -1 ) {
			for( s in actors ) if( s.def.group == last ) jumpActor(s, pc);
		} else {
			for( j in first...last + 1 ) if( j >= 0 && j < actors.length ) jumpActor(actors[j], pc);
		}
	}

	/** 外灌 CG 库 actor 的身体贴图+调色板 (C: KK_Result3_Body%02d → 模式库槽 + CheerGirl_Palette%02d
	 *  → word_4B9290 段, sub_471F33 L56143-56180); faceTile/faceRow 可选
	 *  (KK_Result1: CheerGirl_Face 行 = girl.face, sub_478607)。 */
	public function setActorBody(objIdx:Int, body:BMPImage, pal:ColorPalette, ?faceTile:h2d.Tile, ?faceRow:Int):Bool {
		if( objIdx < 0 || objIdx >= actors.length ) return false;
		var a = actors[objIdx];
		var lib = a.libSlot < cgLibs.length ? cgLibs[a.libSlot] : null;
		if( lib == null || lib.tp == null || lib.cg == null || lib.cg.length == 0 ) return false;
		if( a.sp == null ) {
			if( a.bit != null ) { a.bit.remove(); a.bit = null; }
			a.sp = new FighterSprite(this);
		}
		a.sp.bodyTile = Bmp2Tile.get('demo_xbody_${scriptName}_$objIdx', body, pal, 0);
		a.sp.faceTile = faceTile;
		a.sp.headTile = null;
		if( faceTile != null ) { a.sp.cgFace = true; a.sp.faceId = faceRow != null ? faceRow : 0; }
		a.sp.patterns = lib.tp;
		a.sp.setFrame(lib.cg[0], a.flip);
		a.kind = 1;
		return true;
	}

	/** 领奖台队长头部 (C: actor+80 = member0 charId → CharData head/skin 联动,
	 *  sub_475DB0/sub_4724BD L56374-56390): 正常角色 Face/Head 合成 — faceId 走
	 *  FACE_TILE_TABLE 表情格, headId 走 Head.bmp 条 (facePat≥128 帧)。 */
	public function setActorHead(objIdx:Int, charId:Int, faceTile:h2d.Tile, headTile:h2d.Tile, faceId:Int, headId:Int):Bool {
		if( objIdx < 0 || objIdx >= actors.length ) return false;
		var a = actors[objIdx];
		if( a.sp == null ) return false;
		a.charIdx = charId;
		a.sp.cgFace = false;
		a.sp.faceTile = faceTile;
		a.sp.headTile = headTile;
		a.sp.faceId = faceId;
		a.sp.headId = headId;
		return true;
	}

	/** actor+140 锚点偏移 (sub_475E10) — 领奖台同名次并列 x 错位。 */
	public function setActorOffset(objIdx:Int, dx:Int) {
		if( objIdx >= 0 && objIdx < actors.length ) actors[objIdx].dx = dx;
	}

	public function setActorHidden(objIdx:Int, h:Bool) {
		if( objIdx >= 0 && objIdx < actors.length ) actors[objIdx].hidden = h;
	}

	// ================= 解析 =================

	function parse(text:String) {
		var section = "";
		for( raw in text.split("\n") ) {
			var line = StringTools.trim(raw);
			if( line == "" ) continue;
			if( StringTools.startsWith(line, "//") || StringTools.startsWith(line, "/") ) continue;
			switch( line ) {
				case "#INIT": section = "INIT"; continue;
				case "#PUT": section = "PUT"; continue;
				case "#MOVE": section = "MOVE"; continue;
				case "#STRING": section = "STRING"; continue;
				case "#SOUND": section = "SOUND"; continue;
				case "#ETC": section = "ETC"; continue;
				case "#INITEND", "#PUTEND", "#MOVEEND", "#STRINGEND", "#SOUNDEND", "#ETCEND":
					section = ""; continue;
				default:
			}
			var parts = line.split(",").map(StringTools.trim);
			var tok = [for( p in parts ) if( p.length > 0 ) p];
			if( tok.length == 0 ) continue;

			switch( section ) {
				case "INIT":
					switch( tok[0] ) {
						case "LoadBmp": bgPath = path(tok[1]); palDecls.push({ op: "bg", a: 0, b: 0 });
						case "LoadBackBmp": palDecls.push({ op: "back", a: backBmpPaths.length, b: 0 }); backBmpPaths.push(path(tok[1]));
						case "NextDemoFileName": nextDemo = path(tok[1]);
						case "BgmFileName": bgmName = tok[1];
						case "EntryPat":
							// EntryPat, srcX srcY, w, h, transp, num (6 token, 前2可空格分隔)
							var nums = readNums(tok);
							if( nums.length >= 6 ) {
								entryPats.push({ x: nums[0], y: nums[1], w: nums[2], h: nums[3], transp: nums[4], num: nums[5], base: 0 });
							}
						case "LoadCharGraphic":
							// LoadCharGraphic, 槽, body.bmp, TP.dat, CG.dat [,flag [,pal [,face.bmp]]]
							var slot = pi(tok[1]);
							while( cgLibs.length <= slot ) cgLibs.push(null);
							var lib = { body: null, tp: null, cg: null, face: null, flag: 0 };
							cgLibs[slot] = lib;
							pendingLibLoads.push({ slot: slot, body: path(tok[2]), tp: path(tok[3]), cg: path(tok[4]),
								flag: tok.length > 5 ? pi(tok[5]) : 0,
								face: tok.length > 7 ? path(tok[7]) : null });
							if( tok[2] != null && StringTools.endsWith(tok[2].toLowerCase(), ".bmp") )
								palDecls.push({ op: "cg", a: slot, b: 0 });
						case "LoadCGTP":
							// LoadCGTP, 槽, TP.dat, CG.dat [,flag] — flag→+25 颜面路径 (0=普通)
							var slot = pi(tok[1]);
							while( cgLibs.length <= slot ) cgLibs.push(null);
							cgLibs[slot] = { body: null, tp: null, cg: null, face: null, flag: 0 };
							pendingLibLoads.push({ slot: slot, body: null, tp: path(tok[2]), cg: path(tok[3]),
								flag: tok.length > 4 ? pi(tok[4]) : 0, face: null });
						case "CopyPalettes": // 调色板槽克隆: CopyPalettes, 源槽, 目标槽 → 载入完成后应用
							if( tok.length > 2 ) palDecls.push({ op: "copy", a: pi(tok[1]), b: pi(tok[2]) });
						default:
					}
				case "PUT":
					// layer, x, y, z, *NAME [, dx, dy [,组号(尾参)] [,flip]] — KK_Result* 省略 dx/dy (默认 0)
					if( tok.length >= 5 && StringTools.startsWith(tok[4], "*") ) {
						var group = tok.length > 7 ? pi(tok[7]) : 0;
						var p:PutDef = {
							layer: pi(tok[0]),
							x: pi(tok[1]), y: pi(tok[2]), z: pi(tok[3]),
							cmdStart: labelStart(tok[4].substr(1)),
							dx: tok.length > 5 ? pi(tok[5]) : 0,
							dy: tok.length > 6 ? pi(tok[6]) : 0,
							group: group,
							pal: tok.length > 8 ? pi(tok[8]) : 0, // 第9列 → +85 初始调色板槽
							name: tok[4].substr(1),
						};
						puts.push(p);
					}
				case "MOVE":
					if( StringTools.startsWith(tok[0], "*") ) {
						// *NAME[, 首条命令操作数...] — 标签记当前命令行号
						var name = tok[0].substr(1);
						labels.set(name, cmds.length);
						if( tok.length > 1 ) pushCmd([for( i in 1...tok.length ) tok[i]]);
					} else {
						pushCmd(tok);
					}
				case "STRING":
					if( tok.length >= 2 ) {
						var id = pi(tok[0]);
						while( strings.length <= id ) strings.push(null);
						while( resNames.length <= id ) resNames.push(null);
						if( id < 10 ) resNames[id] = tok[1];
						strings[id] = tok[1];
					}
				case "SOUND":
					if( tok.length >= 2 ) {
						var sid = pi(tok[0]);
						while( soundNames.length <= sid ) soundNames.push(null);
						soundNames[sid] = tok[1];
					}
				case "ETC":
				default:
			}
		}
		// MAIN 标签缺省 (无 MOVE 段脚本)
		if( !labels.exists("MAIN") ) labels.set("MAIN", cmds.length);
		// 第二遍: 解析 *NAME 引用 (cmd11 gosub / cmd17 goto 的目标操作数); *this±N = 当前命令号+N
		var thisRe = ~/^this([+-]\d+)?$/;
		for( r in labelRefs ) {
			if( r.ci < cmds.length && r.field < cmds[r.ci].length ) {
				if( thisRe.match(r.name) ) {
					var off = thisRe.matched(1);
					cmds[r.ci][r.field] = r.ci + (off == null ? 0 : Std.parseInt(off));
				} else {
					cmds[r.ci][r.field] = labels.exists(r.name) ? labels.get(r.name) : 0;
				}
			}
		}
		// 绑定 puts 的起始指令 (原版 sub_486B0E 查表)
		for( p in puts ) {
			if( labels.exists(p.name) ) {
				p.cmdStart = labels.get(p.name);
			}
		}
	}

	/** 压入命令：vN 编码为变量引用；标签记录真实字段（opcode23 的目标在 field4）。 */
	function pushCmd(tok:Array<String>) {
		var cmd:Array<Int> = [];
		for( i => t in tok ) {
			var f = Std.parseInt(t);
			if( f != null ) {
				cmd.push(f);
			} else if( StringTools.startsWith(t, "v") ) {
				var vi = Std.parseInt(t.substr(1));
				cmd.push(vi == null ? 0 : VAR_REF + vi);
			} else if( StringTools.startsWith(t, "*") ) {
				var name = t.substr(1);
				labelRefs.push({ ci: cmds.length, field: i, name: name });
				cmd.push(0);
			} else {
				cmd.push(0);
			}
		}
		cmds.push(cmd);
	}

	inline function evalOperand(v:Int):Int {
		if( v < VAR_REF ) return v;
		var i = v - VAR_REF;
		return i >= 0 && i < demoVars.length ? demoVars[i] : 0;
	}

	function setVar(i:Int, value:Int) {
		if( i < 0 ) return;
		while( demoVars.length <= i ) demoVars.push(0);
		demoVars[i] = value;
	}

	/** sub_4623AC：故事演示 opcode22 的数据选择器。 */
	function storyValue(selector:Int, arg:Int):Int {
		var S = kd.core.StoryData;
		return switch( selector ) {
			case 0:
				var point = S.points.length > 0 ? S.points[0] : 0;
				Std.int(100 * point / Math.max(1, 4 * S.round));
			case 1: S.profiles[1].baseCharId;
			case 2: S.profiles[0].typeId;
			case 3: S.profiles[1].typeId;
			case 4: S.profiles[0].baseCharId;
			case 5: S.pitCount;
			case 6: S.finalBossTypes.length > 0 ? S.finalBossTypes[0] : 0;
			case 7: Std.random(Std.int(Math.max(1, arg)));
			case 8:
				var s = arg >= 0 && arg < strings.length ? strings[arg] : null;
				var n = s == null ? null : Std.parseInt(s);
				n == null ? 0 : n;
			default: 0;
		};
	}

	var labelRefs:Array<{ ci:Int, field:Int, name:String }> = [];

	var pendingLibLoads:Array<{ slot:Int, body:String, tp:String, cg:String, face:String, flag:Int }> = [];

	static function path(p:String):String {
		return StringTools.replace(p, "\\", "/");
	}

	static function pi(s:String):Int {
		var n = Std.parseInt(s);
		return n == null ? 0 : n;
	}

	/** EntryPat token: "0 0, 32, 8, -1, 1" → [0,0,32,8,-1,1] (token0 含空格分隔两数) */
	static function readNums(tok:Array<String>):Array<Int> {
		var out:Array<Int> = [];
		for( t in tok ) {
			var segs = t.split(" ");
			for( s in segs ) {
				var v = Std.parseInt(StringTools.trim(s));
				if( v != null ) out.push(v);
			}
		}
		return out;
	}

	function labelStart(name:String):Int {
		// PUT 时标签尚未解析 (MOVE 段在后) — 存名字, 资源加载完后统一解析
		return -1;
	}

	// ================= 资源加载 =================

	function loadAssets() {
		pendingLoads = 0;
		var onOne = function() {
			pendingLoads--;
			if( pendingLoads <= 0 ) start();
		};
		var need = 0;
		if( bgPath != null ) need++;
		need += backBmpPaths.length;
		for( l in pendingLibLoads ) {
			if( l.body != null ) need++;
			if( l.tp != null ) need++;
			if( l.cg != null ) need++;
			if( l.face != null ) need++;
		}
		need++; // KFont (Font00.bmp / Font01.bmp)
		pendingLoads = need;

		KFont.ensure(onOne);

		if( bgPath != null ) {
			Kd.load(bgPath, b -> Bmp.parse(b), bmp -> {
				if( bmp != null ) {
					bgPal = bmp.palette;
					patSourceBmp = bmp;
					// LoadBmp 不渲染 (sub_49B9E0 只登记切图源): Opening.bmp 全图是 EntryPat 素材集。
					// transp=0 → 调色板索引0 透明键; transp=-1 → 不透明切片 (sub_49D318 L76192)
					patSource = Bmp2Tile.get('demo_bg_$scriptName', bmp, bmp.palette, 0);
					patSourceOpaque = Bmp2Tile.get('demo_bg_${scriptName}_op', bmp, bmp.palette, -1);
				}
				onOne();
			});
		}
		for( i => p in backBmpPaths ) {
			Kd.load(p, b -> Bmp.parse(b), bmp -> {
				if( bmp != null ) {
					backPals[i] = bmp.palette;
					var t = Bmp2Tile.get('demo_back_${scriptName}_$i', bmp, bmp.palette, -1);
					var bm = new h2d.Bitmap(t, this);
					// LoadBackBmp 即场景背景 (KK_Result1/3 底图): 首图立即显示, 后续槽由 cmd10 系命令切换
					bm.visible = (i == 0);
					backBmps.push(bm);
				}
				onOne();
			});
		}
		for( l in pendingLibLoads ) {
			var lib = cgLibs[l.slot];
			lib.flag = l.flag;
			if( l.body != null ) {
				Kd.load(l.body, b -> Bmp.parse(b), bmp -> { lib.body = bmp; onOne(); });
			}
			if( l.tp != null ) {
				Kd.load(l.tp, b -> TilePat.parse(b), tp -> { lib.tp = tp; onOne(); });
			}
			if( l.cg != null ) {
				Kd.load(l.cg, b -> CharGraphic.parse(b), cg -> { lib.cg = cg; onOne(); });
			}
			if( l.face != null ) {
				Kd.load(l.face, b -> Bmp.parse(b), bmp -> { lib.face = bmp; onOne(); });
			}
		}
	}

	var patSource:h2d.Tile = null;        // LoadBmp 切图源 (调色板索引0 透明键)
	var patSourceOpaque:h2d.Tile = null;  // 同图无透明键 (EntryPat transp=-1 用)
	var backBitmap:h2d.Bitmap = null;     // cmd10 替换的背景槽内容 (OpeningBack01, 精灵之下)

	// ================= 场景构建 =================

	function start() {
		if( started ) return;
		started = true;
		if( chainEntryName != null && nextDemo != null && chainEntryName.toLowerCase() == nextDemo.toLowerCase() ) nextDemo = null;
		registerPalettes();
		// EntryPat → 全局帧表: 帧 id = 声明序累加编址 (sub_49D318 L76139: 行优先,
		// 每行 ceil((图宽-srcX)/w) 列; w/h=-1 取图宽高; num=-1 = floor(图高/h)*floor(图宽/w))。
		// 渲染 CG id = demo+304(EP0 基址) + cmd1 帧号 → 复刻基址 0, cmd1 帧号即全局帧 id
		buildFrames();
		// 空白 320x240 背景槽 (sub_49CB92, LoadBmp 不渲染): cmd10 前的唯一底层画面
		// 置于最底 — LoadBackBmp 底图 (加载期已入列) 与 cmd10 替换图均盖其上
		base = new h2d.Bitmap(h2d.Tile.fromColor(0xffffff, 320, 240), this);
		addChildAt(base, 0);
		// cmd10 用资源 bmp 整图替换背景槽内容 (OpeningBack01), 绘于所有精灵之下
		backBitmap = new h2d.Bitmap(null, this);
		backBitmap.visible = false;
		// cmd8 闪屏覆盖层 (背景之上/精灵之下, ~2 ticks 自清 — BACKFLASH 交替节奏推断)
		flashG = new h2d.Graphics(this);
		flashG.visible = false;
		// cmd28 影子层 (精灵之下); cmd27 特效层在 PUT 循环后创建 (精灵之上)
		shadowG = new h2d.Graphics(this);
		// PUT 精灵 → Actor: 位置 x,y 为 1/100 单位 (×100); 锚点偏移 dx,dy 为像素
		for( p in puts ) {
			var startCmd = p.cmdStart >= 0 ? p.cmdStart : (labels.exists(p.name) ? labels.get(p.name) : 0);
			var a:Actor = {
				def: p,
				x: p.x * 100, y: p.y * 100, z: p.z * 100,
				vx: 0, vy: 0, vz: 0, ax: 0, ay: 0, az: 0,
				dx: p.dx, dy: p.dy,
				frame: -1, wait: 0, // +44 初值 -1 = 未收到 cmd1 前不画本体 (sub_49D318 L69385)
				flip: false, flip56: false, flip60: false,
				charIdx: -1,
				pal: p.pal, shadow: 0, tileX: false, tileY: false,
				parX: 100, parY: 100, ovl84: 0,
				palUsed: -1, palVerUsed: -1, tg: null, bitVFlip: false,
				hidden: false, frozen: false, active: true,
				gosubCount: 0, gosubTarget: 0, gosubRet: 0, gosubTicks: 0,
				loopTarget: startCmd, // 255 回 PUT 起始命令 (+16)
				smTicks: 0, evt: [for( i in 0...8 ) 0],
				cur: startCmd,
				kind: kindOf(p),
				sp: null, bit: null, bitFlip: false, lastFrame: -999,
				libSlot: libSlotOf(p),
			};
			buildVisual(a);
			actors.push(a);
		}
		// cmd27 特效层 (精灵之上/幕布之下)
		fxRoot = new h2d.Object(this);
		// cmd20 黑幕 (64 级 alpha, 精灵之上/字幕之下; sub_457408)
		fadeB = new h2d.Bitmap(h2d.Tile.fromColor(0x000000, 320, 240), this);
		fadeB.visible = false;
		// BGM
		if( bgmName != null ) SoundBank.playBgm(bgmName);
		// 字幕窗口 (原版 (16,200) 黑底 288x32 CG 槽, 字符 8x16 格 (sub_47F958 / sub_47F211))
		dialog = new h2d.Object(this);
		var g = new h2d.Graphics(dialog);
		g.beginFill(0x000000, 1.0);
		g.drawRect(16, 200, 288, 32);
		g.endFill();
		dialogContainer = new h2d.Object(dialog);
		dialog.visible = false;
	}

	/** 调色板对象槽注册 (C: 4952720+8*idx 全局调色板对象): 资源按 #INIT 声明序取首个空槽,
	 *  CopyPalettes 向显式目标槽写克隆; cmd32 就地改写槽内容 (palVer 版本号触发贴图重建)。 */
	function registerPalettes() {
		demoPals = []; palVer = [];
		var next = 0;
		function alloc(pal:ColorPalette) {
			while( next < demoPals.length && demoPals[next] != null ) next++;
			while( palVer.length <= next ) palVer.push(0);
			demoPals[next] = pal;
			next++;
		}
		for( d in palDecls ) {
			switch( d.op ) {
				case "cg":
					var lib = d.a < cgLibs.length ? cgLibs[d.a] : null;
					if( lib != null && lib.body != null ) alloc(lib.body.palette);
				case "bg":
					if( bgPal != null ) { bgPalSlot = next; alloc(bgPal); bgPalVerUsed = 0; }
				case "back":
					if( d.a < backPals.length && backPals[d.a] != null ) alloc(backPals[d.a]);
				case "copy":
					while( demoPals.length <= d.b ) demoPals.push(null);
					while( palVer.length <= d.b ) palVer.push(0);
					if( d.a >= 0 && d.a < demoPals.length && demoPals[d.a] != null )
						demoPals[d.b] = kd.parsers.Palette.clone(demoPals[d.a]);
				default:
			}
		}
	}

	/** actor 当前调色板 (C +86 槽 → 调色板对象); 无槽/越界 → CG 库自带调色板。 */
	function palOf(a:Actor):ColorPalette {
		if( a.pal >= 0 && a.pal < demoPals.length && demoPals[a.pal] != null ) return demoPals[a.pal];
		var lib = a.libSlot < cgLibs.length ? cgLibs[a.libSlot] : null;
		return lib != null && lib.body != null ? lib.body.palette : null;
	}

	function kindOf(p:PutDef):Int {
		// 0=EntryPat 切片, 1=CG 库; 所有 PUT 都是普通精灵 (*MAIN 也显示帧 0 = 2003 卡,
		// cmd18 下标区间 1..16 不含它; 组号只是 cmd18 分组标签)
		if( entryPats.length > 0 && patSource != null && (cgLibs.length == 0 || p.group <= entryPats.length) ) return 0;
		if( cgLibs.length > 0 ) return 1;
		return 2;
	}

	function libSlotOf(p:PutDef):Int {
		// LoadCharGraphic 槽: 复刻按声明序 (单库脚本=0)
		for( i in 0...cgLibs.length ) if( cgLibs[i] != null ) return i;
		return 0;
	}

	/** 帧表构建/重建 (cmd32 改写 LoadBmp 调色板槽后 patSource 换肤 → 全帧 op 换底)。 */
	function buildFrames() {
		frames = [];
		if( patSource == null ) return;
		var bw = Std.int(patSource.width), bh = Std.int(patSource.height);
		for( ep in entryPats ) {
			var w = ep.w < 0 ? bw : ep.w;
			var h = ep.h < 0 ? bh : ep.h;
			if( w <= 0 || h <= 0 ) continue;
			var cols = Std.int(Math.ceil((bw - ep.x) / w));
			if( cols < 1 ) cols = 1;
			var n = ep.num >= 0 ? ep.num : Std.int(bh / h) * Std.int(bw / w);
			// transp=调色板索引透明键(0=索引0), -1=整块不透明 (L76192-76208)
			var src = ep.transp < 0 ? patSourceOpaque : patSource;
			for( i in 0...n )
				frames.push({ x: ep.x + (i % cols) * w, y: ep.y + Std.int(i / cols) * h, w: w, h: h, op: src });
		}
	}

	/** actor 用体图 tile (调色板槽+版本入 key — cmd29 换槽 / cmd32 改写后重建)。 */
	function bodyTileOf(a:Actor, lib:{ body:BMPImage, tp:Array<TilePattern>, cg:Array<CharGraphicFrame>, face:BMPImage, flag:Int }):h2d.Tile {
		var pal = palOf(a);
		a.palUsed = a.pal;
		a.palVerUsed = a.pal >= 0 && a.pal < palVer.length ? palVer[a.pal] : 0;
		return Bmp2Tile.get('demo_body_${scriptName}_${a.libSlot}_p${a.pal}_v${a.palVerUsed}',
			lib.body, pal != null ? pal : lib.body.palette, 0);
	}

	function buildVisual(a:Actor) {
		if( a.kind >= 1 ) {
			var lib = a.libSlot < cgLibs.length ? cgLibs[a.libSlot] : null;
			if( lib != null && lib.body != null && lib.tp != null && lib.cg != null ) {
				var sp = new FighterSprite(this);
				sp.bodyTile = bodyTileOf(a, lib);
				sp.faceTile = lib.face != null ? Bmp2Tile.get('demo_face_${scriptName}_${a.libSlot}', lib.face, lib.face.palette, 0) : null;
				sp.headTile = null;
				sp.cgFace = lib.flag == 1; // renderRec+25 → sub_478607 32x16 颜面格
				sp.faceId = a.charIdx >= 0 ? a.charIdx : 0;
				// kind≥2 = 角色合成渲染 (sub_4788FA): charIdx(+80) → CharData 的 Face/Head 合成
				if( a.kind >= 2 && a.charIdx >= 0 ) {
					var cDef = a.charIdx < kd.res.Assets.chars.length ? kd.res.Assets.chars[a.charIdx] : null;
					if( cDef != null && kd.res.Assets.faceBmp != null ) {
						sp.cgFace = false;
						sp.faceTile = Bmp2Tile.get('face', kd.res.Assets.faceBmp, kd.res.Assets.faceBmp.palette, 0);
						sp.faceId = cDef.faceId;
						if( kd.res.Assets.headBmp != null ) {
							var hp = palOf(a);
							sp.headTile = Bmp2Tile.get('demo_head_${scriptName}_${a.pal}_v${a.palVerUsed}',
								kd.res.Assets.headBmp, hp != null ? hp : kd.res.Assets.headBmp.palette, 0);
							sp.headId = cDef.headId;
						}
					}
				}
				sp.patterns = lib.tp;
				sp.setFrame(lib.cg[0]);
				a.sp = sp;
				return;
			}
		}
		// +64/+68 平铺 → TileGroup (renderAll 按帧宽/高环绕平铺)
		if( a.tileX || a.tileY ) {
			a.tg = new h2d.TileGroup(null, this);
			return;
		}
		var bm = new h2d.Bitmap(null, this);
		a.bit = bm;
	}

	// ================= 每帧 =================

	public function tick() {
		if( !started ) return;
		fxTick++; // 特效闪烁源 (C dword_4B93B0 全局帧奇偶)

		for( a in actors ) {
			stepMovement(a);
			stepCommand(a);
		}
		// 字幕打字机 (sub_47F211): 每 dialogSpeed tick 显示一字, \w[N]/\./\| 为本字前等待; KFont 点阵
		if( dialog.visible && (dialogQueue.length > 0 || dialogCountdown > 0) ) {
			if( dialogCountdown > 0 ) {
				dialogCountdown--;
			}
			if( dialogCountdown <= 0 && dialogQueue.length > 0 ) {
				while( dialogQueue.length > 0 ) {
					var tok = dialogQueue.shift();
					switch( tok ) {
						case DSpeed(sp):
							dialogSpeed = sp <= 0 ? 4 : sp;
						case DWait(w):
							if( w > 0 ) {
								dialogCountdown = w;
								break;
							}
						case DChar(ch, col, row):
							var cx = 16 + 8 * col;
							var cy = 200 + 16 * row + 8; // row 0: 208, row 1: 224
							KFont.emitChar(dialogContainer, ch, cx, cy);
							dialogCountdown = dialogSpeed;
							break;
					}
				}
			}
		}
		// cmd8 闪屏为持续填充 (开机白/手紙黑), 仅 cmd10 或下一条 cmd8 更换/清除
		// cmd20 幕布 64 级 alpha: mode1 淡入 / mode2 淡出 (sub_457408; arg2 非0 → 白幕)
		if( fadeLeft > 0 ) {
			fadeLeft--;
			var level = Std.int(fadeLeft * 64 / Math.max(1, fadeTotal));
			var a64 = fadeMode == 1 ? 64 - level : level;
			fadeB.visible = a64 > 0;
			fadeB.alpha = a64 / 64;
		}
		// cmd39 BGM 渐变 (sub_440CD0): pct=100*counter/ticks; mode1 淡出=100-pct / mode2 淡入=pct
		if( bgmFadeLeft > 0 && SoundBank.bgmChannel != null ) {
			bgmFadeLeft--;
			var pct = Std.int(100 * (bgmFadeTotal - bgmFadeLeft) / Math.max(1, bgmFadeTotal));
			var vol = (bgmFadeMode == 1 ? 100 - pct : pct) / 100;
			SoundBank.bgmChannel.volume = SoundBank.bgmVolume * (vol < 0 ? 0 : (vol > 1 ? 1 : vol));
		}
		// cmd27 特效槽生命周期 (sub_4419F6 L37306-37453): 逐 tick 推进, 死亡出池
		if( fxs.length > 0 ) {
			for( i in 0...fxs.length ) {
				var f = fxs[fxs.length - 1 - i];
				if( stepFx(f) ) fxs.remove(f);
			}
		}
		renderAll();
		// 原版先推进和绘制，再处理结束请求；关帘期间其余演员/字幕继续更新。
		if( allowSkip && kd.core.UiInput.confirm() ) finishRequested = true;
		if( finishRequested && !finished ) finish();
	}

	/** 特效槽单步 (sub_4419F6 L37306-37453): ++age; 进入 age0 那拍做登记初始化
	 *  (type1 x/y −4/−4 = 格心对偏移点; type17 param≠0 先镜像 x 再 −4/−4)。
	 *  文字条 2..16 存储侧上浮 y−1 @ age%3==0 (spawn 预跑拍即 −1, 全程 −20px)。
	 *  返回 true = 死亡出池; type17 存活=属主仍 AID96, cmd27 无主 → 入场即死。 */
	function stepFx(f:{ x:Float, y:Float, type:Int, age:Int, param:Int }):Bool {
		f.age++;
		if( f.age == 0 ) {
			if( f.type == 1 ) { f.x -= 4; f.y -= 4; }
			else if( f.type == 17 ) { if( f.param != 0 ) f.x = -f.x; f.x -= 4; f.y -= 4; }
		}
		if( f.type >= 2 && f.type <= 16 && f.age % 3 == 0 ) f.y -= 1;
		return switch( f.type ) {
			case 1: f.age >= 6;                              // L37327
			case 17: true;                                   // 无主 → 即死 (L37334-37354 存活性判据)
			case 18: f.age >= 24;                            // L37355-37363
			case 19: f.age >= 31;                            // L37364-37380
			case 20: f.age >= 20;                            // L37381-37385
			default: f.age >= 60;                            // 文字条 2..16 (L37390-37400); ≥21 C 无死期, 兜底 60
		};
	}

	/** 运动积分 (sub_48CD23): 100 = 1px; 加速度作用于速度后积分位置; z≤0 着地触发事件槽2。 */
	function stepMovement(a:Actor) {
		if( !a.active || a.frozen ) return;
		a.vx += a.ax; a.vy += a.ay; a.vz += a.az;
		a.x += a.vx; a.y += a.vy; a.z += a.vz;
		// 着地 (cmd4 事件槽2 → 一次性跳标签, sub_48CD23 j1): z 落地清零速度
		if( a.z <= 0 && a.vz < 0 ) {
			a.z = 0; a.vz = 0; a.az = 0;
			if( a.evt[2] > 0 ) { var pc = a.evt[2]; a.evt[2] = 0; a.cur = pc; a.wait = 0; }
		}
		// cmd30 平滑移动自动停 (+164): 计时到 → 清速度槽
		if( a.smTicks > 0 && --a.smTicks == 0 ) { a.vx = 0; a.vy = 0; a.vz = 0; }
	}

	/** 命令解释 (sub_48A94C): 每 tick 一条；execCmd 抽出供 cmd33 区间派发复用。 */
	function stepCommand(a:Actor) {
		if( !a.active || a.frozen ) return;
		// gosub 限时 (+152): 倒计时到 → 清计数返回调用点 (无限循环的 *Run/*JumpLoop 由此退出)
		if( a.gosubTicks > 0 && --a.gosubTicks == 0 ) {
			a.gosubCount = 0;
			a.cur = a.gosubRet;
			a.wait = 0;
		}
		if( a.wait > 0 ) {
			a.wait--;
			if( a.wait > 0 ) return;
		}
		var guard = 0;
		while( guard++ < 64 ) {
			if( a.cur < 0 || a.cur >= cmds.length ) {
				a.cur = a.loopTarget; // 原版越界回绕到 PUT 起始命令, 不终止演示
			}
			var r = execCmd(a, cmds[a.cur], 0);
			if( r == 2 ) return;
			if( r == 0 ) a.cur++;
		}
	}

	/** 执行一条命令。返回 0=游标前进继续 / 1=游标已改写继续 / 2=本 tick 停止 (等待或结束)。
	 *  fromRange!=0 时由 cmd33 派发 — 等待/跳转语义落到目标演员上 (C 同)。 */
	function execCmd(a:Actor, c:Array<Int>, fromRange:Int):Int {
		function C(i:Int):Int return i < c.length ? evalOperand(c[i]) : 0;
		switch( c[0] ) {
			case 1: // 帧+等待: 1, frame, ticks (原版 *(this+10) = ticks，sub_48A94C L68400)
				a.frame = C(1);
				var ticks = C(2);
				a.cur++;
				if( ticks > 0 ) {
					a.wait = ticks;
					return 2;
				}
				return 1;
			case 3: // 物理槽对 (op,val)×6 (sub_48A94C L68411-68450): 槽=+116..136 [vx,vy,vz,ax,ay,az];
				// op 0=不写 1=设 2=*v/100 3=+=v 4=*=v 5=设且槽0/3(vx,ax)按 +52 朝向取负
				var slots = [a.vx, a.vy, a.vz, a.ax, a.ay, a.az];
				for( i in 0...6 ) {
					var op  = C(2*i+1);
					var val = C(2*i+2);
					switch( op ) {
						case 1: slots[i] = val;
						case 2: slots[i] = Std.int(slots[i] * val / 100);
						case 3: slots[i] += val;
						case 4: slots[i] *= val;
						case 5: slots[i] = ((i == 0 || i == 3) && a.flip) ? -val : val;
						default:
					}
				}
				a.vx = slots[0]; a.vy = slots[1]; a.vz = slots[2];
				a.ax = slots[3]; a.ay = slots[4]; a.az = slots[5];
			case 4: // 事件槽: 4, 类型,*标签 [,类型,*标签...] (L68452-68474: +160+8*type=pc); 全 0 → 清空
				var anyEvt = false;
				for( i in 1...c.length ) if( c[i] != 0 ) { anyEvt = true; break; }
				if( anyEvt ) {
					for( j in 0...8 ) {
						var ty = C(2*j+1);
						var pc = C(2*j+2);
						if( ty > 0 && ty <= 7 ) a.evt[ty] = pc;
					}
				} else {
					a.evt = [for( i in 0...8 ) 0];
				}
			case 8: // 背景槽填充 (DDBLT_COLORFILL): 8, r, g, b [, left, top, right, bottom]
				// 整槽填充(无矩形)=重置槽内容; 矩形填充累积在已有内容上 (sub_4A0337 逐矩形改写):
				// 参数为 Windows API RECT (left, top, right, bottom)，非 (x, y, w, h)
				// 手紙段黑槽 + *BACKFLASH (0,68,320,132) 紫色条带 => 高度 132-68=64 与特写对齐
				var col = ((c.length > 1 ? C(1) : 255) << 16) | ((c.length > 2 ? C(2) : 255) << 8) | (c.length > 3 ? C(3) : 255);
				var hasRect = c.length > 7;
				if( !hasRect ) flashG.clear();
				flashG.beginFill(col, 1);
				var rx = hasRect ? C(4) : 0;
				var ry = hasRect ? C(5) : 0;
				var rw = hasRect ? (C(6) - C(4)) : 320;
				var rh = hasRect ? (C(7) - C(5)) : 240;
				flashG.drawRect(rx, ry, rw, rh);
				flashG.endFill();
				flashG.visible = true;
			case 9: // 播 WAV: 9, resIdx, ch
				playRes(C(1));
			case 10: // 背景槽替换: 10, resIdx (整图 1 帧不透明, sub_48941E → sub_49DA45)
				showBack(C(1), true);
			case 11: // gosub: 11, *目标, 次数 [,tick 上限] — 255=无限循环, +152 上限到自动返回 (L68525-68536)
				a.gosubRet = a.cur + 1;
				a.gosubTarget = C(1);
				a.gosubCount = C(2) != 0 ? C(2) : 1;
				a.gosubTicks = C(3);
				a.cur = C(1);
				return 1;
			case 12: // 锚点直置: 12, dx, dy (像素 +140/+144); 第 3 参 C 侧为 +52 水平翻转 (sub_48A94C case 0xCu)
				// 1=取反(toggle), 2=正向(unflip), 3=镜像(flip)
				a.dx = C(1); a.dy = C(2);
				if( c.length > 3 ) {
					if( C(3) == 1 ) a.flip = !a.flip;
					else if( C(3) == 2 ) a.flip = false;
					else if( C(3) == 3 ) a.flip = true;
				}
			case 13: // 坐标: 13, x, y, z [,flag] — flag≠0 相对加, 否则绝对 (×100, case 0xD)
				if( c.length > 4 && C(4) != 0 ) {
					a.x += C(1) * 100; a.y += C(2) * 100; a.z += C(3) * 100;
				} else {
					a.x = C(1) * 100; a.y = C(2) * 100;
					if( c.length > 3 ) a.z = C(3) * 100;
				}
			case 14: // 字幕: 14, stringId [,持续ticks] — 无 op1 时保持到下一条 14/19 清除 (sub_48A94C L68564)
				showDialog(C(1));
				if( c.length > 2 && C(2) > 0 ) {
					a.cur++;
					a.wait = C(2);
					return 2;
				}
			case 15: // 字幕窗使能 (demo+1292, sub_48E0D0): 15, flag — 0 → 窗隐藏且打字机暂停
				winEnable = C(1);
				syncDialogVis();
			case 16: // 音效 (L68587-68614): 16, mode, snd, freq%, vol%, reuse —
				// mode==0 → 系统 SE 槽 0..59 (SE_TABLE); mode!=0 → #SOUND id (Smile.wav 冷笑等)
				var vol = c.length > 4 && C(4) > 0 ? C(4) / 100 : 1.0; // op3=音量% (频率%/重用近似忽略)
				if( C(1) != 0 ) {
					playSoundEntry(C(2), vol);
				} else {
					var n = kd.fighter.Fighter.seNameFor(C(2));
					if( n != null && n != "" ) SoundBank.playSe(n, vol);
				}
			case 17: // goto
				if( C(1) != a.cur ) { a.cur = C(1); return 1; }
			case 18: // 批量显隐与冻结 (sub_489530 / sub_48A94C)
				// op0!=0: 显示且解冻; op0==0: 冻结 (op1==2 时显, 其余隐)
				var show = C(1) != 0 || C(2) == 2;
				var frozen = C(1) == 0;
				if( C(3) < 0 ) {
					for( s in actors ) {
						if( s.def.group == C(4) ) {
							s.hidden = !show;
							s.frozen = frozen;
						}
					}
				} else {
					var last = C(4) < actors.length - 1 ? C(4) : actors.length - 1;
					var gi = C(3);
					while( gi <= last ) {
						actors[gi].hidden = !show;
						actors[gi].frozen = frozen;
						gi++;
					}
				}
			case 19: // 清除字幕窗口 (sub_48A94C case 0x13 → sub_47FA81)
				dialogOn = false;
				syncDialogVis();
				if( dialogContainer != null ) dialogContainer.removeChildren();
				dialogQueue = [];
				dialogCountdown = 0;
			case 22: // dest = storyValue(selector, arg)
				if( c.length > 2 ) setVar(C(1), storyValue(C(2), C(3)));
			case 23: // if lhs cmp rhs → label
				if( c.length > 4 ) {
					var lhs = C(1), rhs = C(3);
					var yes = switch( C(2) ) {
						case 0: lhs == rhs; case 1: lhs != rhs; case 2: lhs < rhs;
						case 3: lhs > rhs; case 4: lhs <= rhs; case 5: lhs >= rhs; default: false;
					};
					if( yes ) { a.cur = C(4); return 1; }
				}
			case 24: // dest op= rhs
				if( c.length > 3 ) {
					var i = C(1), old = i >= 0 && i < demoVars.length ? demoVars[i] : 0;
					var rhs = C(3);
					var value = switch( C(2) ) {
						case 0: rhs; case 1: old + rhs; case 2: old - rhs; case 3: old * rhs;
						case 4: Std.int(old / (rhs == 0 ? 1 : rhs)); case 5: old % (rhs == 0 ? 1 : rhs); default: old;
					};
					setVar(i, value);
				}
			case 20: // 幕布淡入淡出 (sub_4573CB): 20, 0=淡入/1=淡出, ticks(-1→缺省 8), color(≠0→白幕)
				fadeMode = C(1) + 1;
				fadeTotal = C(2) > 0 ? C(2) : 8;
				fadeLeft = fadeTotal;
				var fc = C(3) != 0 ? 0xffffff : 0x000000;
				if( fc != fadeColor ) {
					fadeColor = fc;
					fadeB.tile = h2d.Tile.fromColor(fc, 320, 240);
				}
			case 21: // +48 渲染种类 (case 0x15): 0=EntryPat / 1=CG库精灵 / ≥2=角色合成
				// (StaffRoll 21,2|21,3 切带调色板变体的合成渲染; DD_EndDemo02 21,1 回 CG 库)
				var nk = C(1);
				if( nk != a.kind ) { a.kind = nk; rebuildVisual(a); }
			case 25: // 演员区间跳标签: 25, first, last, *pc (sub_489629; first=-1 → 组号==last 全部)
				if( c.length > 3 ) jumpActorRange(C(1), C(2), C(3));
			case 26: // 组坐标同步 (sub_48A2C2): 26, group — 同组全员对齐到本 actor 的 x/y/z
				for( s in actors ) if( s != a && s.def.group == C(1) ) {
					s.x = a.x; s.y = a.y; s.z = a.z;
				}
			case 27: // 特效槽 (sub_48A94C case 0x1B L68759-68775 → sub_4561A5):
				// 27, type, abs, ox, oy — abs!=0 绝对屏位; ==0 → ox+调用者x/100, oy+调用者y/100
				// (仅 +104/+108, 无锚点 dx/dy、无 z); age=-1 入场立即预跑一拍 (sub_441980)
				var fx = { x: C(3) + (C(2) == 0 ? a.x / 100 : 0.0),
					y: C(4) + (C(2) == 0 ? a.y / 100 : 0.0),
					type: C(1), age: -1, param: 0 };
				if( !stepFx(fx) ) fxs.push(fx); // 预跑即死 (type17 无主) 不入池
			case 28: // 影子开关 (+92, case 0x1C): 28, flag — 非0 → 脚下绘制椭圆影
				a.shadow = C(1);
			case 29: // +86 调色板槽号: 29, id (case 0x1D) — 换槽后重建贴图
				var np = C(1);
				if( np != a.pal ) { a.pal = np; a.palUsed = -1; }
			case 30: // 平滑移动: 30, enX,tgtX, enY,tgtY, enZ,tgtZ, ticks, flag (case 0x1E)
				// 使能轴速度 = (目标*100-位置)/ticks 写入速度槽; flag → +164 自动停计时
				var mvTicks = C(7);
				if( mvTicks == 0 ) mvTicks = 1;
				if( c.length > 2 && C(1) != 0 ) a.vx = Std.int((C(2) * 100 - a.x) / mvTicks);
				if( c.length > 4 && C(3) != 0 ) a.vy = Std.int((C(4) * 100 - a.y) / mvTicks);
				if( c.length > 6 && C(5) != 0 ) a.vz = Std.int((C(6) * 100 - a.z) / mvTicks);
				if( c.length > 8 && C(8) != 0 ) a.smTicks = mvTicks < 0 ? -mvTicks : mvTicks;
			case 31: // 朝向/翻转槽 (case 0x1F): 31, +52 [,+56 [,+60]] — +52: 2=取反,≠3 → =arg==1;
				// +56/+60: 1=取反, 其余非 0 → =arg==3; 有效水平镜像 = +52 XOR +56, +60=垂直翻转
				var f0 = C(1);
				if( f0 == 2 ) a.flip = !a.flip; else if( f0 != 3 ) a.flip = (f0 == 1);
				var f1 = C(2);
				if( f1 == 1 ) a.flip56 = !a.flip56; else if( f1 != 0 ) a.flip56 = (f1 == 3);
				var f2 = C(3);
				if( f2 == 1 ) a.flip60 = !a.flip60; else if( f2 != 0 ) a.flip60 = (f2 == 3);
			case 32: // 调色板单色填充 (sub_4A0B26): 32, 槽, r, g, b [, flag] — 就地改写槽并 bump 版本
				var pi32 = C(1);
				if( pi32 >= 0 && pi32 < demoPals.length && demoPals[pi32] != null ) {
					var pal = demoPals[pi32];
					var r = C(2) < 0 ? 0 : (C(2) > 255 ? 255 : C(2));
					var g = C(3) < 0 ? 0 : (C(3) > 255 ? 255 : C(3));
					var b = C(4) < 0 ? 0 : (C(4) > 255 ? 255 : C(4));
					for( i in 1...256 ) pal[i] = { r: r, g: g, b: b, a: 255 };
					palVer[pi32]++;
				}
			case 33: // 范围命令 (sub_489B1D): 33, first, last [,行数] — 对 PUT 下标区间执行后续 n 条;
				// first=-1 → 组号==last 的全部。派发命令副作用落在目标演员上 (C 同)。
				var n = c.length > 3 && C(3) > 0 ? C(3) : 1;
				var lo = C(1), hi = C(2);
				for( k in 1...n + 1 ) {
					var ci = a.cur + k;
					if( ci < 0 || ci >= cmds.length ) break;
					if( lo == -1 ) {
						for( s in actors ) if( s.def.group == hi ) execCmd(s, cmds[ci], 1);
					} else {
						var lastI = hi < actors.length - 1 ? hi : actors.length - 1;
						for( gi in lo...lastI + 1 ) if( gi >= 0 ) execCmd(actors[gi], cmds[ci], 1);
					}
				}
				a.cur += n; // 跳过被派发的 n 行
			case 34: // 相机 X (sub_486947 派生): 34, mode, val — mode1: camX=val-160; mode2: camX+=val
				if( C(1) == 2 ) camX += C(2);
				else camX = C(2) - 160;
			case 35: // 平铺开关 (+64/+68, case 0x23): 35, xOp, yOp — 0=保持 1=开 2=关 3=取反
				a.tileX = flagOp(a.tileX, C(1));
				a.tileY = flagOp(a.tileY, C(2));
				var tiled = a.tileX || a.tileY;
				if( (tiled && a.tg == null && a.bit != null) || (!tiled && a.tg != null) ) rebuildVisual(a);
			case 36: // 视差率 (+72/+74, case 0x24): 36, enX, sx, enY, sy — 非0使能, 默认 100%
				if( c.length > 2 && C(1) != 0 ) a.parX = C(2);
				if( c.length > 4 && C(3) != 0 ) a.parY = C(4);
			case 37: // +84 合成叠层 id (case 0x25, sub_4788FA 末参) — 存槽备查
				a.ovl84 = C(1);
			case 38: // +80 角色/啦啦队索引: 38, idx (case 0x26, sub_475DB0)
				a.charIdx = C(1);
				if( a.kind >= 2 ) rebuildVisual(a); // 合成渲染的颜面/头随 charIdx 变
			case 39: // BGM 渐变 (sub_440CD0): 39, dir, ticks — dir0=淡出 dir1=淡入
				bgmFadeMode = C(1) + 1;
				bgmFadeTotal = C(2) > 0 ? C(2) : 8;
				bgmFadeLeft = bgmFadeTotal;
			case 40, 41, 42, 43: // 舞台对象/地图属性编辑 — 演示 VM 内无舞台对象表, 脚本亦未用 → 跳过
			case 253: // 切场景: 253, 名字索引 → nextDemo
				var nextId = C(1);
				nextDemo = nextId >= 0 && nextId < strings.length ? strings[nextId] : null;
				a.active = false;
				finishRequested = true;
				return 2;
			case 254: // 演示结束
				a.active = false;
				finishRequested = true;
				return 2;
			case 255: // 循环 (+148): 255=无限 → 回主体起点 (由 +152 限时退出); >1 → 减计跳回;
				// =1 → 返回 gosubRet; 顶层 → 回 PUT 起始命令 (+16)
				if( a.gosubCount == 255 ) {
					a.cur = a.gosubTarget;
				} else if( a.gosubCount > 1 ) {
					a.gosubCount--;
					a.cur = a.gosubTarget;
				} else if( a.gosubCount == 1 ) {
					a.gosubCount = 0;
					a.cur = a.gosubRet;
				} else {
					a.cur = a.loopTarget;
				}
				return 1;
			default:
		}
		return 0;
	}

	inline function flagOp(cur:Bool, op:Int):Bool {
		return switch( op ) { case 1: true; case 2: false; case 3: !cur; default: cur; };
	}

	/** 字幕窗可见性 = 有内容 && cmd15 使能 (demo+1292 门控绘制与打字机)。 */
	function syncDialogVis() {
		if( dialog != null ) dialog.visible = dialogOn && winEnable != 0;
	}

	/** cmd21 渲染种类切换 / cmd29 调色板切换后的视觉重建 (kind0→位图, ≥1→CG/合成精灵)。 */
	function rebuildVisual(a:Actor) {
		if( a.sp != null ) { a.sp.remove(); a.sp = null; }
		if( a.bit != null ) { a.bit.remove(); a.bit = null; }
		a.tg = null;
		a.palUsed = -1; a.lastFrame = -999;
		buildVisual(a);
	}

	// cmd12 = 锚点 dx/dy 直置 (+翻转), cmd13 = 绝对坐标瞬移; Actor.dx 承放脚本内锚点 (PUT dx 起步)

	function playRes(resIdx:Int) {
		if( resIdx < 0 ) { SoundBank.stopBgm(); return; }
		var p = resIdx < resNames.length ? resNames[resIdx] : null;
		if( p == null ) return;
		p = StringTools.replace(p, "\\", "/");
		var low = p.toLowerCase();
		if( StringTools.endsWith(low, ".wav") ) {
			var n = p.substr(p.lastIndexOf("/") + 1);
			SoundBank.playBgm(n.substr(0, n.length - 4));
		} else if( StringTools.endsWith(low, ".bmp") ) {
			// cmd9 附带 bmp 资源 → 显示为叠加实景 (OpeningBack01)
			Kd.load(path(p), b -> Bmp.parse(b), bmp -> {
				if( bmp != null && backBitmap != null ) {
					var t = Bmp2Tile.get('demo_swap_${scriptName}_$resIdx', bmp, bmp.palette, -1);
					backBitmap.tile = t;
					backBitmap.visible = true;
				}
			});
		}
	}

	/** cmd16 op0≠0: 播 #SOUND 表条目 (原版解析期预载, 复刻即时经 SoundBank). */
	function playSoundEntry(id:Int, ?vol:Float = 1.0) {
		var p = id >= 0 && id < soundNames.length ? soundNames[id] : null;
		if( p == null ) return;
		p = StringTools.replace(p, "\\", "/");
		var low = p.toLowerCase();
		if( StringTools.endsWith(low, ".wav") ) {
			var n = p.substr(p.lastIndexOf("/") + 1);
			SoundBank.playSe(n.substr(0, n.length - 4), vol);
		}
	}

	function showBack(resIdx:Int, vis:Bool) {
		// cmd10 (sub_48941E → sub_49DA45): 资源 bmp 整图 1 帧不透明切入背景槽 (10,2 → OpeningBack01)
		var p = resIdx < resNames.length ? resNames[resIdx] : null;
		if( p == null || !StringTools.endsWith(p.toLowerCase(), ".bmp") ) return;
		Kd.load(path(p), b -> Bmp.parse(b), bmp -> {
			if( bmp != null && backBitmap != null ) {
				var t = Bmp2Tile.get('demo_back_${scriptName}_$resIdx', bmp, bmp.palette, -1);
				backBitmap.tile = t;
				backBitmap.visible = vis;
				// 实景替换空白槽: 同步清掉 cmd8 闪屏 (否则白/黑幕一直盖住场景)
				if( flashG != null ) flashG.visible = false;
			}
		});
	}

	function showDialog(id:Int) {
		if( id < 0 || id >= strings.length || strings[id] == null ) {
			dialogOn = false;
			syncDialogVis();
			if( dialogContainer != null ) dialogContainer.removeChildren();
			dialogQueue = [];
			return;
		}
		var t = strings[id];
		if( dialogContainer != null ) dialogContainer.removeChildren();
		// 整句拷入后逐字打字机 (sub_47F211); 转义 sub_47F6B3: \n 换行 / \w[N] 本字前等待 N tick /
		// \. 15t / \| 60t / \s[n] 逐字速度(<0→4) / $1 心形; 窗口 36 格(8px)换行, 2 行
		dialogQueue = [];
		dialogSpeed = 4;
		var col = 0, row = 0;
		var i = 0;
		while( i < t.length ) {
			var ch = t.charAt(i);
			if( ch == "\\" && i + 1 < t.length ) {
				var n = t.charAt(i + 1);
				if( n == "n" || n == "N" ) {
					if( row < 1 ) { row++; col = 0; }
					i += 2; continue;
				}
				if( n == "." ) { dialogQueue.push(DWait(15)); i += 2; continue; }
				if( n == "|" ) { dialogQueue.push(DWait(60)); i += 2; continue; }
				if( n == "w" || n == "W" ) {
					var mw = ~/\[\s*v?\s*(-?[0-9]+)\s*\]/;
					if( mw.match(t.substr(i + 2)) ) {
						var w = Std.parseInt(mw.matched(1));
						if( w > 0 ) dialogQueue.push(DWait(w));
						i += 2 + mw.matched(0).length;
						continue;
					}
					i += 2; continue;
				}
				if( n == "s" || n == "S" ) {
					var ms = ~/\[\s*(-?[0-9]+)\s*\]/;
					if( ms.match(t.substr(i + 2)) ) {
						var sp = Std.parseInt(ms.matched(1));
						dialogQueue.push(DSpeed(sp <= 0 ? 4 : sp));
						i += 2 + ms.matched(0).length;
						continue;
					}
					i += 2; continue;
				}
				i += 2; continue;
			}
			if( ch == "$" ) {
				if( i + 1 < t.length && t.charAt(i + 1) == "1" ) {
					if( col >= 36 ) {
						if( row < 1 ) { row++; col = 0; }
					}
					dialogQueue.push(DChar("$1", col, row));
					col++;
					i += 2;
					continue;
				}
				var md = ~/^\$[A-Za-z]?[0-9]*(\[[^\]]*\])?/;
				if( md.match(t.substr(i)) ) { i += md.matched(0).length; continue; }
				i++; continue;
			}
			if( col >= 36 ) {
				if( row < 1 ) { row++; col = 0; }
			}
			dialogQueue.push(DChar(ch, col, row));
			col++;
			i++;
		}
		dialogOn = true;
		syncDialogVis();
		dialogCountdown = 0;
	}

	// ================= 渲染 =================

	function renderAll() {
		// 相机: 默认 0, cmd34 显式设置 (StaffRoll 滚动等; 精灵侧按 +72/+74 视差率折减)
		if( base != null ) {
			base.x = -Std.int(camX);
			base.y = -Std.int(camY);
		}
		if( backBitmap != null ) {
			backBitmap.x = -Std.int(camX);
			backBitmap.y = 0;
		}
		// LoadBmp 调色板槽被 cmd32 就地改写 → 切图源换肤 + 全帧表 op 重建
		if( bgPalSlot >= 0 && bgPalSlot < palVer.length && palVer[bgPalSlot] != bgPalVerUsed ) {
			bgPalVerUsed = palVer[bgPalSlot];
			rebuildPatSource();
		}
		// cmd28 影子层每帧重绘 (cmd27 特效层在末尾走 fxRoot)
		shadowG.clear();
		for( a in actors ) {
			if( !a.active ) { hideVisual(a); continue; }
			var bodyHidden = a.frame < 0 || a.hidden;
			// +86 调色板槽变更/被 cmd32 改写 → CG 体图重建 (kind≥1)
			if( !bodyHidden && a.kind >= 1 && a.sp != null ) {
				var pv = a.pal >= 0 && a.pal < palVer.length ? palVer[a.pal] : 0;
				if( a.palUsed != a.pal || a.palVerUsed != pv ) {
					var lib = a.libSlot < cgLibs.length ? cgLibs[a.libSlot] : null;
					if( lib != null && lib.body != null ) a.sp.bodyTile = bodyTileOf(a, lib);
				}
			}
			// 渲染 (sub_48D421): 精灵左上角 = (dx + x/100, dy + y/100 − z/100) − camX/camY×视差率
			// 严格按原版 C 整数坐标截断运算 (sub_48D421 L69407-69420: idiv 整除截断), 杜绝浮点亚像素导致的 WebGL 纹理滤波黑线
			var sx = a.dx + Std.int(a.x / 100) - Std.int(camX * a.parX / 100);
			var sy = a.dy + Std.int(a.y / 100) - Std.int(a.z / 100) - Std.int(camY * a.parY / 100);
			// +92 影子 (frame=-1 时只画影 — 地面 z=0 平面椭圆近似)
			if( a.shadow != 0 && !a.hidden ) {
				var gy = a.dy + Std.int(a.y / 100) - Std.int(camY * a.parY / 100);
				shadowG.beginFill(0x000000, 0.45);
				shadowG.drawEllipse(sx + 12, gy + 2, 11, 3);
				shadowG.endFill();
			}
			if( bodyHidden ) { hideVisual(a); continue; }
			var fx = a.flip != a.flip56; // 有效水平镜像 = +52 XOR +56 (cmd31)
			if( a.kind >= 1 && a.sp != null ) {
				var lib = a.libSlot < cgLibs.length ? cgLibs[a.libSlot] : null;
				if( lib != null && lib.cg != null && a.frame < lib.cg.length ) {
					if( a.sp.frameId != a.frame || a.sp.flipped != fx ) a.sp.setFrame(lib.cg[a.frame], fx);
				}
				a.sp.x = sx;
				a.sp.y = sy;
				if( a.flip60 ) { // +60 垂直翻转 (blit MIRRORUPDOWN)
					a.sp.scaleY = -1;
					a.sp.y += 40; // 近似帧高 (CG 帧 ~40px)
				} else if( a.sp.scaleY != 1 ) a.sp.scaleY = 1;
				a.sp.visible = !a.hidden;
			} else if( a.tg != null ) {
				// +64/+68 平铺 (sub_48D421 L69491-69514): 按帧宽/高取模环绕铺满屏
				var f = a.frame >= 0 && a.frame < frames.length ? frames[a.frame] : null;
				if( f != null ) {
					a.tg.clear();
					var t = f.op.sub(f.x, f.y, f.w, f.h);
					if( fx ) { t.flipX(); t.dx = 0; }
					var w = a.tileX ? f.w : 0, h = a.tileY ? f.h : 0;
					var ox = w > 0 ? sx % w : sx; if( w > 0 && ox > 0 ) ox -= w;
					var oy = h > 0 ? sy % h : sy; if( h > 0 && oy > 0 ) oy -= h;
					var px = ox;
					while( px < 320 ) {
						var py = oy;
						while( py < 240 ) {
							a.tg.add(px, py, t);
							if( h <= 0 ) break;
							py += h;
						}
						if( w <= 0 ) break;
						px += w;
					}
					a.tg.visible = !a.hidden;
				}
			} else if( a.bit != null ) {
				// EntryPat: 帧 +44 = 全局帧 id (EP0 基址 demo+304, 复刻取 0)
				var f = a.frame >= 0 && a.frame < frames.length ? frames[a.frame] : null;
				if( f != null && (a.frame != a.lastFrame || fx != a.bitFlip || a.bit.tile == null) ) {
					a.lastFrame = a.frame;
					a.bitFlip = fx;
					var t = f.op.sub(f.x, f.y, f.w, f.h);
					if( fx ) {
						t.flipX();
						t.dx = 0;
					}
					a.bit.tile = t;
				}
				// 左上角直置 (EntryPat 绘制水平镜像支持: cmd12/31 控制; +60 垂直翻转)
				a.bit.x = sx;
				a.bit.y = sy;
				if( a.flip60 != a.bitVFlip ) {
					a.bitVFlip = a.flip60;
					a.bit.scaleY = a.flip60 ? -1 : 1;
				}
				if( a.flip60 && f != null ) a.bit.y += f.h;
				a.bit.visible = !a.hidden;
			}
		}
		// cmd27 特效 (sub_441DB3 per-type 分派; Effect01 格表/绘制函数与 BattleScene 共用):
		// 无主槽 → x−camX / y 直用 (L37505-37515; 不减 camY)
		if( fxRoot != null ) {
			fxRoot.removeChildren();
			if( kd.res.Assets.effect01 != null ) {
				for( f in fxs ) {
					var bx = f.x - camX, by = f.y;
					switch( f.type ) {
					case 1: // 命中闪光: 格 (age-1)/2 ∈ 0..2, param 翻转 (L37315-37329/37703)
						var c = Std.int((f.age - 1) / 2); if( c < 0 ) c = 0; if( c > 2 ) c = 2;
						kd.core.BattleScene.drawFxCell(fxRoot, c, bx, by, f.param != 0, false);
					case 18: // 翻滚留痕: 格 4+age/8 ∈ 4..6 (L37355-37363/37703)
						kd.core.BattleScene.drawFxCell(fxRoot, 4 + Std.int(f.age / 8), bx, by, f.param != 0, false);
					case 19: // 超必杀入场 (L37587-37676): <15 八向收束环 → 格3 → 格7/8/9 镜像块
						if( f.age < 15 ) {
							var v20 = 32 - Std.int(f.age * f.age / 7);
							for( d in 0...8 ) {
								var dx = kd.core.BattleScene.FX8DX[d], dy = kd.core.BattleScene.FX8DY[d];
								var ax = dx < 0 ? -dx : dx;
								var c = ax == 10 ? 10 : ax == 7 ? 12 : 11;
								kd.core.BattleScene.drawFxCell(fxRoot, c, bx - 4 + Std.int(dx * v20 / 10), by - 4 + Std.int(dy * v20 / 10), dx > 0, dy > 0);
							}
						} else if( f.age < 19 ) kd.core.BattleScene.drawFxCell(fxRoot, 3, bx - 4, by - 4, false, false);
						else if( f.age < 23 ) kd.core.BattleScene.drawFxMirror(fxRoot, 7, bx, by, 8);
						else if( f.age < 27 ) kd.core.BattleScene.drawFxMirror(fxRoot, 8, bx, by, 16);
						else kd.core.BattleScene.drawFxMirror(fxRoot, 9, bx, by, 16);
					case 20: // 水花碎片 (L37677-37702): 双流相位 5n+age, 左右镜像抛物线, 格13/14
						if( f.age <= 12 || fxTick % 2 == 0 ) {
							for( n in 0...2 ) {
								var v7 = 5 * n + f.age;
								if( v7 > 20 ) continue;
								var cell = v7 <= 10 ? 13 : 14;
								var dx = Std.int(v7 / (3 - n)) + 2;
								var dy = Std.int((5 * v7 - 100) * v7 / 100) - 4 - 4 * n;
								kd.core.BattleScene.drawFxCell(fxRoot, cell, bx - dx - 4, by + dy, false, false);
								kd.core.BattleScene.drawFxCell(fxRoot, cell, bx + dx - 4, by + dy, true, false);
							}
						}
					default: // 文字条 2..16 (PICKUP_FX_ROWS; 上浮已走存储侧 stepFx, 渲染直用 f.y)
						var rows = f.type >= 0 && f.type < kd.core.BattleScene.PICKUP_FX_ROWS.length
							? kd.core.BattleScene.PICKUP_FX_ROWS[f.type] : null;
						if( rows == null || rows.length == 0 ) continue;
						for( r in 0...rows.length ) {
							var cells = rows[r];
							var curX = bx - (cells.length == 1 ? 16 : (cells.length >= 3 ? 36 : 24));
							var rowY = by - 8 * r; // type4 第二行上移 8 (byte_4B0671 {3,0} 支)
							for( ci in 0...cells.length ) {
								var c = cells[ci];
								var rc = kd.core.BattleScene.effectCellRect(c);
								var bit = new h2d.Bitmap(kd.res.Assets.effect01.sub(rc.x, rc.y, rc.w, rc.h), fxRoot);
								bit.x = curX;
								bit.y = rowY;
								curX += (c == 24 ? 32 : 24);
							}
						}
					}
				}
			}
		}
	}

	/** cmd32 改写 LoadBmp 调色板槽后: 重建切图源 tile (帧表 op 随之更新)。 */
	function rebuildPatSource() {
		// patSource tile 已按 (key|paletteHash|transp) 缓存 — 调色板对象内容变化后 hash 变 → 重建
		if( bgPal == null ) return;
		// 需保留原 BMPImage: bgPal 就地改写, 重建 tile 需原像素 — patSourceBmp 缓存之
		if( patSourceBmp != null ) {
			patSource = Bmp2Tile.get('demo_bg_$scriptName', patSourceBmp, bgPal, 0);
			patSourceOpaque = Bmp2Tile.get('demo_bg_${scriptName}_op', patSourceBmp, bgPal, -1);
			buildFrames();
		}
	}

	function hideVisual(a:Actor) {
		if( a.bit != null ) a.bit.visible = false;
		if( a.sp != null ) a.sp.visible = false;
		if( a.tg != null ) a.tg.visible = false;
	}

	function finish() {
		if( finished ) return;
		finished = true;
		if( nextDemo != null && nextDemo != "" && onNextDemo != null ) {
			var n = nextDemo;
			onNextDemo(n);
		} else if( onDone != null ) {
			onDone();
		}
	}

	/** 真正离开演出时复位；不能在开始关帘时清掉字幕和渐变。 */
	public function cleanup() {
		started = false;
		dialogOn = false;
		if( dialog != null ) dialog.visible = false;
		// BGM 渐变状态复位, 音量交还 bgmVolume
		bgmFadeMode = 0; bgmFadeLeft = 0;
		if( SoundBank.bgmChannel != null ) SoundBank.bgmChannel.volume = SoundBank.bgmVolume;
	}
}

typedef PutDef = {
	var layer:Int;
	var x:Int; var y:Int; var z:Int;
	var cmdStart:Int;
	var dx:Int; var dy:Int;
	var group:Int;
	var pal:Int;                          // 第9列 → +85 初始调色板槽 (cmd29 写 +86 活动槽)
	var name:String;
}

typedef Actor = {
	var def:PutDef;
	// 脚本坐标 (100 = 1px) 与瞬移偏移
	var x:Int; var y:Int; var z:Int;
	var vx:Int; var vy:Int; var vz:Int;   // +116/+120/+124
	var ax:Int; var ay:Int; var az:Int;   // +128/+132/+136 (cmd3 物理槽)
	var dx:Int; var dy:Int;
	var frame:Int;
	var wait:Int;
	var flip:Bool;                        // +52 (cmd12/31)
	var flip56:Bool;                      // +56 (cmd31): 有效水平镜像 = +52 XOR +56
	var flip60:Bool;                      // +60 (cmd31): 垂直翻转 (blit MIRRORUPDOWN)
	var charIdx:Int;                      // +80 (cmd38 / sub_475DB0, girl/member 索引)
	var pal:Int;                          // +86 活动调色板槽 (PUT +85 初始化; cmd29 写)
	var shadow:Int;                       // +92 (cmd28): 影子开关 (frame=-1 时只画影)
	var tileX:Bool; var tileY:Bool;       // +64/+68 (cmd35): 屏面平铺环绕
	var parX:Int; var parY:Int;           // +72/+74 (cmd36): 相机视差率% (默认100)
	var ovl84:Int;                        // +84 (cmd37): 合成叠层 id (sub_4788FA 末参)
	var hidden:Bool;
	var frozen:Bool;
	var active:Bool;                      // +12: 253/254关闭更新和绘制
	var gosubCount:Int; var gosubTarget:Int; var gosubRet:Int; var loopTarget:Int;
	var gosubTicks:Int;                   // +152: >0 每 tick 递减, 到 0 自动返回 gosubRet
	var smTicks:Int;                      // +164: cmd30 平滑移动自动停计时
	var evt:Array<Int>;                   // +160+8k 事件槽: 类型→标签 pc (类型2=着地, cmd4)
	var cur:Int;
	var kind:Int;
	var libSlot:Int;
	var palUsed:Int; var palVerUsed:Int;  // 已建贴图所用调色板槽+版本 (palette 突变重建)
	var sp:Null<FighterSprite>;
	var bit:Null<h2d.Bitmap>;
	var tg:Null<h2d.TileGroup>;           // +64/+68 平铺路径用
	var bitFlip:Bool; var bitVFlip:Bool;
	var lastFrame:Int;
}

enum DialogToken {
	DChar(ch:String, col:Int, row:Int);
	DWait(ticks:Int);
	DSpeed(speed:Int);
}
