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
	var startRequested = false;
	public var onDone:Void->Void = null;
	public var onNextDemo:String->Void = null;
	/** A/ESC 快进脚本 (故事演示用); 结果演示由宿主驱动节奏 → 关 (C sub_476DC7 门)。 */
	public var allowSkip:Bool = true;
	/** 原版 dword_4B9AEC 起的共享 v0.. 变量；多个 actor 与连续故事演示共用。 */
	public var demoVars:Array<Int>;
	var pendingLoads = 0;
	var started = false;

	public function new(scriptName:String, ?vars:Array<Int>, ?parent:h2d.Object) {
		super(parent);
		this.scriptName = scriptName;
		demoVars = vars == null ? [0, 0, 0, 0, 0, 0, 0, 0] : vars;
		while( demoVars.length < 8 ) demoVars.push(0);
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
						case "LoadBmp": bgPath = path(tok[1]);
						case "LoadBackBmp": backBmpPaths.push(path(tok[1]));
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
						case "LoadCGTP":
							// LoadCGTP, 槽, TP.dat, CG.dat [,flag] — flag→+25 颜面路径 (0=普通)
							var slot = pi(tok[1]);
							while( cgLibs.length <= slot ) cgLibs.push(null);
							cgLibs[slot] = { body: null, tp: null, cg: null, face: null, flag: 0 };
							pendingLibLoads.push({ slot: slot, body: null, tp: path(tok[2]), cg: path(tok[3]),
								flag: tok.length > 4 ? pi(tok[4]) : 0, face: null });
						case "CopyPalettes": // 调色板拷贝: 复刻侧 Bmp2Tile 各组独立, 跳过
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
		// 第二遍: 解析 *NAME 引用 (cmd11 gosub / cmd17 goto 的目标操作数)
		for( r in labelRefs ) {
			if( r.ci < cmds.length && r.field < cmds[r.ci].length ) {
				cmds[r.ci][r.field] = labels.exists(r.name) ? labels.get(r.name) : 0;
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
		// EntryPat → 全局帧表: 帧 id = 声明序累加编址 (sub_49D318 L76139: 行优先,
		// 每行 ceil((图宽-srcX)/w) 列; w/h=-1 取图宽高; num=-1 = floor(图高/h)*floor(图宽/w))。
		// 渲染 CG id = demo+304(EP0 基址) + cmd1 帧号 → 复刻基址 0, cmd1 帧号即全局帧 id
		frames = [];
		if( patSource != null ) {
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
				flag48: 0, charIdx: -1, teamId: -1,
				hidden: false, frozen: false,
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

	function buildVisual(a:Actor) {
		if( a.kind == 1 ) {
			var lib = cgLibs[a.libSlot];
			if( lib != null && lib.body != null && lib.tp != null && lib.cg != null ) {
				var sp = new FighterSprite(this);
				sp.bodyTile = Bmp2Tile.get('demo_body_${scriptName}_${a.libSlot}', lib.body, lib.body.palette, 0);
				sp.faceTile = lib.face != null ? Bmp2Tile.get('demo_face_${scriptName}_${a.libSlot}', lib.face, lib.face.palette, 0) : null;
				sp.headTile = null;
				sp.cgFace = lib.flag == 1; // renderRec+25 → sub_478607 32x16 颜面格
				sp.faceId = a.charIdx >= 0 ? a.charIdx : 0;
				sp.patterns = lib.tp;
				sp.setFrame(lib.cg[0]);
				a.sp = sp;
				return;
			}
		}
		var bm = new h2d.Bitmap(null, this);
		a.bit = bm;
	}

	// ================= 每帧 =================

	public function tick() {
		if( finished || !started ) return;

		// 确认键跳过 (原版 sub_476DC7(0,0) → sub_4571BB)
		if( allowSkip && (kd.core.UiInput.ok() || kd.core.InputEdge.pressed(hxd.Key.ESCAPE)) ) {
			finish();
			return;
		}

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
		// cmd20 黑幕 64 级 alpha: mode1 淡入黑 / mode2 淡出黑 (sub_457408)
		if( fadeLeft > 0 ) {
			fadeLeft--;
			var level = Std.int(fadeLeft * 64 / Math.max(1, fadeTotal));
			var a64 = fadeMode == 1 ? 64 - level : level;
			fadeB.visible = a64 > 0;
			fadeB.alpha = a64 / 64;
		}
		renderAll();
	}

	/** 运动积分 (sub_48CD23): 100 = 1px; 加速度作用于速度后积分位置; z≤0 着地触发事件槽2。 */
	function stepMovement(a:Actor) {
		if( a.frozen ) return;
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

	/** 命令解释 (sub_48A94C): 每 tick 一条 */
	function stepCommand(a:Actor) {
		if( a.frozen ) return;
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
			var c = cmds[a.cur];
			var op = c[0];
			var adv = true;
			switch( op ) {
				case 1: // 帧+等待: 1, frame, ticks (原版 *(this+10) = ticks，sub_48A94C L68400)
					a.frame = c[1];
					var ticks = c.length > 2 ? c[2] : 0;
					a.cur++;
					adv = false;
					if( ticks > 0 ) {
						a.wait = ticks;
						return;
					}
				case 3: // 物理槽对 (op,val)×6 (sub_48A94C L68411-68450): 槽=+116..136 [vx,vy,vz,ax,ay,az];
					// op 0=不写 1=设 2=*v/100 3=+=v 4=*=v 5=设且槽0/3(vx,ax)按 +52 朝向取负
					var slots = [a.vx, a.vy, a.vz, a.ax, a.ay, a.az];
					for( i in 0...6 ) {
						var op  = 2*i+1 < c.length ? c[2*i+1] : 0;
						var val = 2*i+2 < c.length ? c[2*i+2] : 0;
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
							var ty = 2*j+1 < c.length ? c[2*j+1] : 0;
							var pc = 2*j+2 < c.length ? c[2*j+2] : 0;
							if( ty > 0 && ty <= 7 ) a.evt[ty] = pc;
						}
					} else {
						a.evt = [for( i in 0...8 ) 0];
					}
				case 8: // 背景槽填充 (DDBLT_COLORFILL): 8, r, g, b [, left, top, right, bottom]
					// 整槽填充(无矩形)=重置槽内容; 矩形填充累积在已有内容上 (sub_4A0337 逐矩形改写):
					// 参数为 Windows API RECT (left, top, right, bottom)，非 (x, y, w, h)
					// 手紙段黑槽 + *BACKFLASH (0,68,320,132) 紫色条带 => 高度 132-68=64 与特写对齐
					var col = ((c.length > 1 ? c[1] : 255) << 16) | ((c.length > 2 ? c[2] : 255) << 8) | (c.length > 3 ? c[3] : 255);
					var hasRect = c.length > 7;
					if( !hasRect ) flashG.clear();
					flashG.beginFill(col, 1);
					var rx = hasRect ? c[4] : 0;
					var ry = hasRect ? c[5] : 0;
					var rw = hasRect ? (c[6] - c[4]) : 320;
					var rh = hasRect ? (c[7] - c[5]) : 240;
					flashG.drawRect(rx, ry, rw, rh);
					flashG.endFill();
					flashG.visible = true;
				case 9: // 播 WAV: 9, resIdx, ch
					playRes(c[1]);
				case 10: // 背景槽替换: 10, resIdx (整图 1 帧不透明, sub_48941E → sub_49DA45)
					showBack(c[1], true);
				case 11: // gosub: 11, *目标, 次数 [,tick 上限] — 255=无限循环, +152 上限到自动返回 (L68525-68536)
					a.gosubRet = a.cur + 1;
					a.gosubTarget = c[1];
					a.gosubCount = c.length > 2 ? c[2] : 1;
					a.gosubTicks = c.length > 3 ? c[3] : 0;
					a.cur = c[1];
					adv = false;
				case 12: // 锚点直置: 12, dx, dy (像素 +140/+144); 第 3 参 C 侧为 +52 水平翻转 (sub_48A94C case 0xCu)
					// 1=取反(toggle), 2=正向(unflip), 3=镜像(flip)
					a.dx = c[1]; a.dy = c[2];
					if( c.length > 3 ) {
						if( c[3] == 1 ) a.flip = !a.flip;
						else if( c[3] == 2 ) a.flip = false;
						else if( c[3] == 3 ) a.flip = true;
					}
				case 13: // 坐标: 13, x, y, z [,flag] — flag≠0 相对加, 否则绝对 (×100, case 0xD)
					if( c.length > 4 && c[4] != 0 ) {
						a.x += c[1] * 100; a.y += c[2] * 100; a.z += c[3] * 100;
					} else {
						a.x = c[1] * 100; a.y = c[2] * 100;
						if( c.length > 3 ) a.z = c[3] * 100;
					}
				case 14: // 字幕: 14, stringId [,持续ticks] — 无 op1 时保持到下一条 14/19 清除 (sub_48A94C L68564)
					showDialog(c[1]);
					if( c.length > 2 && c[2] > 0 ) {
						var ticks = c[2];
						a.cur++;
						adv = false;
						a.wait = ticks;
						return;
					}
				case 15: // 淡入淡出标志: 忽略 (无屏幕渐变管线)
				case 16: // 音效: 16, op0, #SOUND id [,参数...] — op0≠0 查 #SOUND 播放 (L68587-68614);
					// 2026-09 勘正: 非 CG 组动画 (*????2 的 16,1,0 = 播 Smile.wav 冷笑)
					if( c.length > 1 && c[1] != 0 ) playSoundEntry(c[2]);
				case 17: // goto
					if( c[1] != a.cur ) { a.cur = c[1]; adv = false; }
				case 18: // 批量显隐与冻结 (sub_489530 / sub_48A94C)
					// op0!=0: 显示且解冻; op0==0: 冻结 (op1==2 时显, 其余隐)
					var op0 = c.length > 1 ? c[1] : 0;
					var op1 = c.length > 2 ? c[2] : 0;
					var op2 = c.length > 3 ? c[3] : 0;
					var op3 = c.length > 4 ? c[4] : 0;
					var show = op0 != 0 || op1 == 2;
					var frozen = op0 == 0;
					if( op2 < 0 ) {
						for( s in actors ) {
							if( s.def.group == op3 ) {
								s.hidden = !show;
								s.frozen = frozen;
							}
						}
					} else {
						var last = op3 < actors.length - 1 ? op3 : actors.length - 1;
						var gi = op2;
						while( gi <= last ) {
							actors[gi].hidden = !show;
							actors[gi].frozen = frozen;
							gi++;
						}
					}
				case 19: // 清除字幕窗口 (sub_48A94C case 0x13 → sub_47FA81)
					dialog.visible = false;
					if( dialogContainer != null ) dialogContainer.removeChildren();
					dialogQueue = [];
					dialogCountdown = 0;
				case 22: // dest = storyValue(selector, arg)
					if( c.length > 2 ) setVar(c[1], storyValue(c[2], c.length > 3 ? evalOperand(c[3]) : 0));
				case 23: // if lhs cmp rhs → label
					if( c.length > 4 ) {
						var lhs = evalOperand(c[1]), rhs = evalOperand(c[3]);
						var yes = switch( c[2] ) {
							case 0: lhs == rhs; case 1: lhs != rhs; case 2: lhs < rhs;
							case 3: lhs > rhs; case 4: lhs <= rhs; case 5: lhs >= rhs; default: false;
						};
						if( yes ) { a.cur = c[4]; adv = false; }
					}
				case 24: // dest op= rhs
					if( c.length > 3 ) {
						var i = c[1], old = i >= 0 && i < demoVars.length ? demoVars[i] : 0;
						var rhs = evalOperand(c[3]);
						var value = switch( c[2] ) {
							case 0: rhs; case 1: old + rhs; case 2: old - rhs; case 3: old * rhs;
							case 4: Std.int(old / (rhs == 0 ? 1 : rhs)); case 5: old % (rhs == 0 ? 1 : rhs); default: old;
						};
						setVar(i, value);
					}
				case 20: // 黑幕淡入淡出 (sub_4573CB): 20, 0=淡入黑/1=淡出黑, ticks(-1→缺省 8)
					fadeMode = c[1] + 1;
					fadeTotal = c.length > 2 && c[2] > 0 ? c[2] : 8;
					fadeLeft = fadeTotal;
				case 21: // +48 旗标: 21, 值 (case 0x15)
					a.flag48 = c.length > 1 ? c[1] : 0;
				case 25: // 演员区间跳标签: 25, first, last, *pc (sub_489629; first=-1 → 组号==last 全部)
					if( c.length > 3 ) jumpActorRange(c[1], c[2], c[3]);
				case 29: // +86 队/调色板槽号: 29, id (case 0x1D)
					a.teamId = c.length > 1 ? c[1] : 0;
				case 30: // 平滑移动: 30, enX,tgtX, enY,tgtY, enZ,tgtZ, ticks, flag (case 0x1E)
					// 使能轴速度 = (目标*100-位置)/ticks 写入速度槽; flag → +164 自动停计时
					var mvTicks = c.length > 7 ? c[7] : 0;
					if( mvTicks == 0 ) mvTicks = 1;
					if( c.length > 2 && c[1] != 0 ) a.vx = Std.int((c[2] * 100 - a.x) / mvTicks);
					if( c.length > 4 && c[3] != 0 ) a.vy = Std.int((c[4] * 100 - a.y) / mvTicks);
					if( c.length > 6 && c[5] != 0 ) a.vz = Std.int((c[6] * 100 - a.z) / mvTicks);
					if( c.length > 8 && c[8] != 0 ) a.smTicks = mvTicks < 0 ? -mvTicks : mvTicks;
				case 31: // 朝向/翻转槽 (case 0x1F): 31, +52 [,+56 [,+60]] — +52: 2=取反,≠3 → =arg==1;
					// +56/+60: 1=取反, 其余非 0 → =arg==3
					var f0 = c.length > 1 ? c[1] : 0;
					if( f0 == 2 ) a.flip = !a.flip; else if( f0 != 3 ) a.flip = (f0 == 1);
					var f1 = c.length > 2 ? c[2] : 0;
					if( f1 == 1 ) a.flip56 = !a.flip56; else if( f1 != 0 ) a.flip56 = (f1 == 3);
					var f2 = c.length > 3 ? c[3] : 0;
					if( f2 == 1 ) a.flip60 = !a.flip60; else if( f2 != 0 ) a.flip60 = (f2 == 3);
				case 38: // +80 角色/啦啦队索引: 38, idx (case 0x26, sub_475DB0)
					a.charIdx = c.length > 1 ? c[1] : -1;
				case 26, 27, 28, 33, 34, 35, 36, 37, 39, 40:
					// 复刻未用到的系统/变量命令: 跳过
				case 32: // 调色板单色设置 (sub_4A0B26, 2026-09 勘正: 非翻转镜像) — Opening 未用, 跳过
				case 253: // 切场景: 253, 名字索引 → nextDemo
					finish();
					return;
				case 254: // 演示结束
					finish();
					return;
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
					adv = false;
				default:
			}
			if( adv ) a.cur++;
		}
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
	function playSoundEntry(id:Int) {
		var p = id >= 0 && id < soundNames.length ? soundNames[id] : null;
		if( p == null ) return;
		p = StringTools.replace(p, "\\", "/");
		var low = p.toLowerCase();
		if( StringTools.endsWith(low, ".wav") ) {
			var n = p.substr(p.lastIndexOf("/") + 1);
			SoundBank.playSe(n.substr(0, n.length - 4));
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
			dialog.visible = false;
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
		dialog.visible = true;
		dialogCountdown = 0;
	}

	// ================= 渲染 =================

	function renderAll() {
		// 相机: 默认 0, cmd34 显式设置 (Opening 不用卷动, camX 恒 0)
		if( base != null ) {
			base.x = -Std.int(camX);
			base.y = -Std.int(camY);
		}
		if( backBitmap != null ) {
			backBitmap.x = -Std.int(camX);
			backBitmap.y = 0;
		}
		for( a in actors ) {
			if( a.kind == 2 ) { hideVisual(a); continue; }
			// +44 == -1 (未收到 cmd1) 或 cmd18 隐藏: 只画影不画本体 (+92=0 → 影也没有)
			if( a.frame < 0 || a.hidden ) { hideVisual(a); continue; }
			// 渲染 (sub_48D421): 精灵左上角 = (dx + x/100, dy + y/100 − z/100) − camX/camY
			// 严格按原版 C 整数坐标截断运算 (sub_48D421 L69407-69420: idiv 整除截断), 杜绝浮点亚像素导致的 WebGL 纹理滤波黑线
			var sx = a.dx + Std.int(a.x / 100) - Std.int(camX);
			var sy = a.dy + Std.int(a.y / 100) - Std.int(a.z / 100) - Std.int(camY);
			// EntryPat: 帧 +44 = 全局帧 id (EP0 基址 demo+304, 复刻取 0)
			if( a.kind == 0 && a.bit != null ) {
				if( a.frame != a.lastFrame || a.flip != a.bitFlip || a.bit.tile == null ) {
					a.lastFrame = a.frame;
					a.bitFlip = a.flip;
					var f = a.frame >= 0 && a.frame < frames.length ? frames[a.frame] : null;
					if( f != null ) {
						var t = f.op.sub(f.x, f.y, f.w, f.h);
						if( a.flip ) {
							t.flipX();
							t.dx = 0;
						}
						a.bit.tile = t;
					}
				}
			} else if( a.kind == 1 && a.sp != null ) {
				var lib = cgLibs[a.libSlot];
				if( lib != null && lib.cg != null && a.frame < lib.cg.length ) {
					if( a.sp.frameId != a.frame || a.sp.flipped != a.flip ) a.sp.setFrame(lib.cg[a.frame], a.flip);
				}
			}
			if( a.bit != null ) {
				// 左上角直置 (EntryPat 绘制水平镜像支持: cmd12 控制)
				a.bit.x = sx;
				a.bit.y = sy;
				a.bit.visible = !a.hidden;
			}
			if( a.sp != null ) {
				a.sp.x = sx;
				a.sp.y = sy;
				a.sp.visible = !a.hidden;
			}
		}
	}

	function hideVisual(a:Actor) {
		if( a.bit != null ) a.bit.visible = false;
		if( a.sp != null ) a.sp.visible = false;
	}

	function finish() {
		if( finished ) return;
		finished = true;
		dialog.visible = false;
		if( nextDemo != null && onNextDemo != null ) {
			var n = nextDemo;
			onNextDemo(n);
		} else if( onDone != null ) {
			onDone();
		}
	}
}

typedef PutDef = {
	var layer:Int;
	var x:Int; var y:Int; var z:Int;
	var cmdStart:Int;
	var dx:Int; var dy:Int;
	var group:Int;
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
	var flip56:Bool; var flip60:Bool;     // +56/+60 (cmd31, 渲染未用)
	var flag48:Int;                       // +48 (cmd21)
	var charIdx:Int;                      // +80 (cmd38 / sub_475DB0, girl/member 索引)
	var teamId:Int;                       // +86 (cmd29 / sub_475E30)
	var hidden:Bool;
	var frozen:Bool;
	var gosubCount:Int; var gosubTarget:Int; var gosubRet:Int; var loopTarget:Int;
	var gosubTicks:Int;                   // +152: >0 每 tick 递减, 到 0 自动返回 gosubRet
	var smTicks:Int;                      // +164: cmd30 平滑移动自动停计时
	var evt:Array<Int>;                   // +160+8k 事件槽: 类型→标签 pc (类型2=着地, cmd4)
	var cur:Int;
	var kind:Int;
	var libSlot:Int;
	var sp:Null<FighterSprite>;
	var bit:Null<h2d.Bitmap>;
	var bitFlip:Bool;
	var lastFrame:Int;
}

enum DialogToken {
	DChar(ch:String, col:Int, row:Int);
	DWait(ticks:Int);
	DSpeed(speed:Int);
}
