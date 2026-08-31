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
 * - 解析器 sub_486B0E (L66336)：#INIT → LoadBmp(320x240背景) / EntryPat(切图块→全局CG槽) /
 *   LoadCharGraphic(槽0..2: Body+TP+CG 库) / LoadBackBmp / NextDemoFileName / CopyPalettes / BgmFileName；
 *   #PUT 9 列 (L66988)：layer, x*100, y*100, z, *NAME(起始命令号), dx, dy, 高度修正, flip→EntryPat组号(+76, 1-based)；
 *   #MOVE → 单一全局命令数组，*NAME 标签=命令行号；
 * - 执行：每逻辑 tick 每个精灵游标(+40) 执行一条命令 (sub_48A94C L68246)。
 *   关键命令: 1=帧号+等待(+44=op0,+10=op1), 3=速度分量, 8=屏闪, 9=播WAV(资源表),
 *   10=显示/隐藏资源位图, 11=gosub(重复), 12=瞬移+flip, 13=设速度, 14=字幕(资源表名),
 *   15=淡入淡出标志, 16=CG组动画(帧号,速,透明,反向), 17=goto, 18=批量显隐, 19=速度设, 20=事件,
 *   31=渐变移动(宏), 253=切场景, 254=演示结束, 255=循环(+148 计数→gosub返回点/+156)。
 * - 渲染 (sub_48D421 L69360)：EntryPat 模式 CG槽 = base(组号)+帧号(+44)；
 *   screenX = dx + x/100 − 块宽 − camX；screenY = dy + y/100 − z/100 − camY。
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
	var cgLibs:Array<Null<{ body:BMPImage, tp:Array<TilePattern>, cg:Array<CharGraphicFrame> }>> = [];
	var entryPats:Array<{ x:Int, y:Int, w:Int, h:Int, transp:Int, num:Int, base:Int }> = [];
	var puts:Array<PutDef> = [];
	var labels:Map<String, Int> = new Map();
	var cmds:Array<Array<Int>> = [];        // 全局命令流 (每条 = opcode + 操作数)
	var strings:Array<String> = [];         // #STRING 表 (0..9 资源行, >=10 台词)
	var resNames:Array<String> = [];        // #STRING 0-9 资源行路径
	var nextDemo:String = null;
	var bgmName:String = null;

	// ---- 运行时精灵 ----
	var actors:Array<Actor> = [];
	var camX:Float = 0; // cmd34 显式设置 (sub_486947), 默认 0
	var camY:Float = 0;
	var backBmps:Array<h2d.Bitmap> = [];

	// ---- 字幕窗口 ----
	var dialog:h2d.Object;
	var dialogText:h2d.Text;
	var dialogTimer:Int = 0;

	// ---- 状态 ----
	var finished = false;
	var startRequested = false;
	public var onDone:Void->Void = null;
	public var onNextDemo:String->Void = null;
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
							// LoadCharGraphic, 槽, body.bmp, TP.dat, CG.dat [,flag [,pal]]
							var slot = pi(tok[1]);
							while( cgLibs.length <= slot ) cgLibs.push(null);
							var lib = { body: null, tp: null, cg: null };
							cgLibs[slot] = lib;
							pendingLibLoads.push({ slot: slot, body: path(tok[2]), tp: path(tok[3]), cg: path(tok[4]) });
						case "LoadCGTP":
							// LoadCGTP, 槽, TP.dat, CG.dat [,flag]
							var slot = pi(tok[1]);
							while( cgLibs.length <= slot ) cgLibs.push(null);
							cgLibs[slot] = { body: null, tp: null, cg: null };
							pendingLibLoads.push({ slot: slot, body: null, tp: path(tok[2]), cg: path(tok[3]) });
						case "CopyPalettes": // 调色板拷贝: 复刻侧 Bmp2Tile 各组独立, 跳过
						default:
					}
				case "PUT":
					// layer, x, y, z, *NAME, dx, dy [,组号(尾参)] [,flip]
					if( tok.length >= 7 && StringTools.startsWith(tok[4], "*") ) {
						var group = tok.length > 7 ? pi(tok[7]) : 0;
						var p:PutDef = {
							layer: pi(tok[0]),
							x: pi(tok[1]), y: pi(tok[2]), z: pi(tok[3]),
							cmdStart: labelStart(tok[4].substr(1)),
							dx: pi(tok[5]), dy: pi(tok[6]),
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
				case "SOUND", "ETC":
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

	var pendingLibLoads:Array<{ slot:Int, body:String, tp:String, cg:String }> = [];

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
		}
		pendingLoads = need;
		if( need == 0 ) { start(); return; }

		if( bgPath != null ) {
			Kd.load(bgPath, b -> Bmp.parse(b), bmp -> {
				if( bmp != null ) {
					// 索引0 = 透明 (原版背景层色键): Opening.bmp 上 240 行是素材集 (绿=透明底),
					// cmd10 叠加的 OpeningBack01 才是实景; EntryPat 切片源 = 本图
					var t = Bmp2Tile.get('demo_bg_$scriptName', bmp, bmp.palette, 0);
					var bm = new h2d.Bitmap(t, this);
					bgBitmap = bm;
					patSource = t;
				}
				onOne();
			});
		}
		for( i => p in backBmpPaths ) {
			Kd.load(p, b -> Bmp.parse(b), bmp -> {
				if( bmp != null ) {
					var t = Bmp2Tile.get('demo_back_${scriptName}_$i', bmp, bmp.palette, -1);
					var bm = new h2d.Bitmap(t, this);
					bm.visible = false;
					backBmps.push(bm);
				}
				onOne();
			});
		}
		for( l in pendingLibLoads ) {
			var lib = cgLibs[l.slot];
			if( l.body != null ) {
				Kd.load(l.body, b -> Bmp.parse(b), bmp -> { lib.body = bmp; onOne(); });
			}
			if( l.tp != null ) {
				Kd.load(l.tp, b -> TilePat.parse(b), tp -> { lib.tp = tp; onOne(); });
			}
			if( l.cg != null ) {
				Kd.load(l.cg, b -> CharGraphic.parse(b), cg -> { lib.cg = cg; onOne(); });
			}
		}
	}

	var bgBitmap:h2d.Bitmap = null;   // LoadBmp 底层 (素材集/透明0) — EntryPat 切片源
	var patSource:h2d.Tile = null;    // EntryPat 切片源 tile (与 bgBitmap 同图)
	var backBitmap:h2d.Bitmap = null; // cmd10 显示的叠加实景 (OpeningBack01)

	// ================= 场景构建 =================

	function start() {
		if( started ) return;
		started = true;
		// EntryPat 切块 → 图块表 (entryTiles[k][n] = Tile)
		for( k in 0...entryPats.length ) {
			var ep = entryPats[k];
			ep.base = k; // 复刻: 组号 = 行号, 块寻址 = entryTiles[group-1][frame]
		}
		// cmd9/10 叠加实景层 (OpeningBack01): 预建于角色层之下
		backBitmap = new h2d.Bitmap(null, this);
		backBitmap.visible = false;
		// PUT 精灵 → Actor: 位置 x,y 为 1/100 单位 (×100); 锚点偏移 dx,dy 为像素
		for( p in puts ) {
			var a:Actor = {
				def: p,
				x: p.x * 100, y: p.y * 100, z: p.z * 100,
				vx: 0, vy: 0, vz: 0,
				dx: p.dx, dy: p.dy,
				frame: -1, wait: 0, // +44 初值 -1 = 未收到 cmd1 前不画本体 (sub_49D318 L69385)
				flip: false, hidden: false,
				gosubCount: 0, gosubTarget: 0, gosubRet: 0, loopTarget: 0,
				cur: labels.exists(p.name) ? labels.get(p.name) : labels.get("MAIN"),
				kind: kindOf(p),
				sp: null, bit: null, bitFlip: false,
				gxs: 0, gys: 0, gzs: 0, gSteps: 0, gClear: 0,
				libSlot: libSlotOf(p),
			};
			buildVisual(a);
			actors.push(a);
		}
		// BGM
		if( bgmName != null ) SoundBank.playBgm(bgmName);
		// 字幕窗口 (原版 (16,200) 黑底, 底部 40px 高)
		dialog = new h2d.Object(this);
		var g = new h2d.Graphics(dialog);
		g.beginFill(0x000000, 0.85);
		g.drawRect(16, 198, 288, 42);
		g.endFill();
		g.lineStyle(1, 0xffffff, 0.8);
		g.drawRect(16, 198, 288, 42);
		dialogText = UiKit.text("", 24, 200, dialog, 0xffffff, 13);
		dialogText.maxWidth = 272;
		dialogText.lineSpacing = 2;
		dialog.visible = false;
	}

	function kindOf(p:PutDef):Int {
		// 0=EntryPat 切片 (Opening), 1=CG 库 (TigerDemo 等), 2=MAIN 背景锚点
		if( p.group <= 0 ) return 2;
		if( entryPats.length >= p.group ) return 0;
		return 1;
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
				sp.faceTile = null;
				sp.headTile = null;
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
		if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) || kd.core.InputEdge.pressed(hxd.Key.ESCAPE) ) {
			finish();
			return;
		}

		for( a in actors ) {
			stepMovement(a);
			stepCommand(a);
		}
		// 字幕倒计时
		if( dialog.visible && dialogTimer > 0 ) {
			dialogTimer--;
			if( dialogTimer <= 0 ) dialog.visible = false;
		}
		renderAll();
	}

	/** 运动/渐变积分 (sub_48CD23): 100 = 1px */
	function stepMovement(a:Actor) {
		a.x += a.vx; a.y += a.vy; a.z += a.vz;
		if( a.gSteps > 0 ) {
			a.gSteps--;
			a.x += a.gxs; a.y += a.gys; a.z += a.gzs;
			if( a.gSteps == 0 && a.gClear != 0 ) { a.vx = 0; a.vy = 0; a.vz = 0; }
		}
	}

	/** 命令解释 (sub_48A94C): 每 tick 一条 */
	function stepCommand(a:Actor) {
		if( a.wait > 0 ) { a.wait--; return; }
		var guard = 0;
		while( guard++ < 64 ) {
			if( a.cur < 0 || a.cur >= cmds.length ) { finish(); return; }
			var c = cmds[a.cur];
			var op = c[0];
			var adv = true;
			switch( op ) {
				case 1: // 帧+等待: 1, frame, ticks
					a.frame = c[1];
					a.wait = Std.int(Math.max(0, c[2] - 1));
					a.cur++;
					adv = false; // 等待期间保持该帧
				case 3: // 速度分量: 3, vIdx(1..6), value (加算)
					if( c.length > 2 ) {
						var vi = c[1], v = c[2];
						if( vi == 1 ) a.vx = v; else if( vi == 2 ) a.vy = v; else if( vi == 3 ) a.vz = v;
					}
				case 8: // 屏闪 (区域+颜色): 忽略
				case 9: // 播 WAV: 9, resIdx, ch
					playRes(c[1]);
				case 10: // 显示/隐藏资源位图: 10, resIdx
					showBack(c[1], true);
				case 11: // gosub: 11, *目标, 次数
					a.gosubRet = a.cur + 1;
					a.gosubCount = c.length > 2 ? c[2] : 1;
					a.gosubTarget = c[1];
					a.cur = c[1];
					adv = false;
				case 12: // 瞬移: 12, dx, dy [,flipMode] (像素直置 +140/+144)
					a.dx = c[1]; a.dy = c[2];
					if( c.length > 3 ) {
						if( c[3] == 1 ) a.flip = !a.flip;
						else if( c[3] == 2 ) a.flip = false;
						else if( c[3] == 3 ) a.flip = true;
					}
				case 13: // 设速度: 13, vx, vy [,vz] (case 0xD: 速度分量直接置值)
					a.vx = c[1]; a.vy = c[2];
					if( c.length > 3 ) a.vz = c[3];
				case 14: // 字幕: 14, stringId [,持续ticks] — 无 op1 时保持到下一条 14/13 清除 (sub_48A94C L68564)
					showDialog(c[1]);
					if( c.length > 2 && c[2] > 0 ) a.wait = c[2] - 1;
				case 15: // 淡入淡出标志: 忽略 (无屏幕渐变管线)
				case 16: // CG 动画: 16, ?, 帧号, 速, 透明, 反向 — Opening 不用, 简化为直接设帧
					if( c.length > 2 ) a.frame = c[2];
				case 17: // goto
					if( c[1] != a.cur ) { a.cur = c[1]; adv = false; }
				case 18: // 批量显隐 (作用其他精灵): 18, op, ?, 起组, 终组 — 对当前actor忽略
				case 19: // 清除字幕窗口 (sub_48A94C case 0x13 → sub_47FA81)
					dialog.visible = false;
					dialogTimer = 0;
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
				case 20, 21, 25, 26, 27, 28, 29, 30, 33, 34, 35, 36, 37, 38, 39, 40:
					// 复刻未用到的系统/变量命令: 跳过
				case 31: // 渐变移动宏: 31, 目标x, 目标y, 目标z, 步数 (目标像素, 内部 1/100)
					var steps = Std.int(Math.max(1, c[4]));
					a.gxs = Std.int((c[1] * 100 - a.x) / steps);
					a.gys = Std.int((c[2] * 100 - a.y) / steps);
					a.gzs = c.length > 3 ? Std.int((c[3] * 100 - a.z) / steps) : 0;
					a.gSteps = steps;
					a.gClear = c.length > 5 ? c[5] : 0;
				case 32: // 翻转: 32, mode, val
					if( c.length > 2 ) {
						if( c[1] == 1 ) { if( c[2] == 1 ) a.flip = !a.flip; else if( c[2] == 2 ) a.flip = false; else if( c[2] == 3 ) a.flip = true; }
					}
				case 253: // 切场景: 253, 名字索引 → nextDemo
					finish();
					return;
				case 254: // 演示结束
					finish();
					return;
				case 255: // 循环
					if( a.gosubCount > 0 ) {
						a.gosubCount--;
						a.cur = a.gosubRet;
					} else {
						a.cur = a.loopTarget != 0 ? a.loopTarget : a.cur;
					}
					adv = false;
				default:
			}
			if( adv ) a.cur++;
			if( a.wait > 0 ) { a.wait--; return; }
		}
	}

	// cmd12 dx/dy 与 cmd13 速度都作用于精灵锚点; 复刻用 dx 字段承放脚本内位移 (PUT dx 初值)
	// Actor.dx = 当前瞬移偏移 (PUT dx 起步)

	function playRes(resIdx:Int) {
		if( resIdx < 0 ) { SoundBank.stopBgm(); return; }
		var p = resIdx < resNames.length ? resNames[resIdx] : null;
		if( p == null ) return;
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

	function showBack(resIdx:Int, vis:Bool) {
		// cmd10: 按 #STRING 资源名显示叠加位图 (10,2 → OpeningBack01)
		var p = resIdx < resNames.length ? resNames[resIdx] : null;
		if( p == null || !StringTools.endsWith(p.toLowerCase(), ".bmp") ) return;
		Kd.load(path(p), b -> Bmp.parse(b), bmp -> {
			if( bmp != null && backBitmap != null ) {
				var t = Bmp2Tile.get('demo_back_${scriptName}_$resIdx', bmp, bmp.palette, -1);
				backBitmap.tile = t;
				backBitmap.visible = vis;
			}
		});
	}

	function showDialog(id:Int) {
		if( id < 0 || id >= strings.length || strings[id] == null ) {
			dialog.visible = false;
			return;
		}
		var t = strings[id];
		// 保持显示直到下一条 14 / 13(-1) 清除 (原版 cmd14 无 op1 不自动关闭)
		t = ~/\\w\[\d+\]/gi.replace(t, "");
		t = ~/\$[0-9]+/g.replace(t, "");
		t = ~/\\s\[\d+\]/gi.replace(t, "");
		t = ~/\\n/g.replace(t, "\n");
		dialogText.text = t;
		dialog.visible = true;
		dialogTimer = 0;
	}

	// ================= 渲染 =================

	function renderAll() {
		// 相机: 默认 0, cmd34 显式设置 (Opening 不用卷动, camX 恒 0)
		if( bgBitmap != null ) {
			bgBitmap.x = -camX;
			bgBitmap.y = -camY;
		}
		if( backBitmap != null ) {
			backBitmap.x = -camX;
			backBitmap.y = -camY;
		}
		for( a in actors ) {
			if( a.kind == 2 ) { hideVisual(a); continue; }
			// +44 == -1 (未收到 cmd1): 只画影不画本体 (sub_48D421 L69385 → sub_48DD3C)
			if( a.frame < 0 ) { hideVisual(a); continue; }
			// 渲染 (sub_48D421): screenX = dx(+140) + x(+104)/100 − 块宽 − camX;
			// screenY = dy(+144) + y(+108)/100 − z(+112)/100 − camY
			var sx = a.dx + a.x / 100 - camX;
			var sy = a.dy + a.y / 100 - a.z / 100 - camY;
			// EntryPat: 组 = def.group (1-based), 帧 = +44 (cmd1 op0)
			var w:Float = 0, h:Float = 0;
			if( a.kind == 0 && a.bit != null ) {
				var g = a.def.group - 1;
				if( g >= 0 && g < entryPats.length && patSource != null ) {
					var ep = entryPats[g];
					var src = patSource;
					if( src != null && ep.w > 0 && ep.h > 0 && ep.x + ep.w <= src.width && ep.y + ep.h <= src.height ) {
						var n = a.frame % Math.max(1, ep.num);
						a.bit.tile = src.sub(ep.x + (n % maxCols(ep)) * ep.w, ep.y + Std.int(n / maxCols(ep)) * ep.h, ep.w, ep.h);
					}
					w = ep.w; h = ep.h;
				}
			} else if( a.kind == 1 && a.sp != null ) {
				var lib = cgLibs[a.libSlot];
				if( lib != null && lib.cg != null && a.frame < lib.cg.length ) {
					if( a.sp.frameId != a.frame ) a.sp.setFrame(lib.cg[a.frame], a.flip);
				}
				w = 0; h = 0; // FighterSprite 自带部件布局, dx/dy 为左上锚
			}
			if( a.bit != null ) {
				a.bitFlip = a.flip;
				a.bit.x = sx - w;
				a.bit.y = sy - h;
				a.bit.visible = !a.hidden;
			}
			if( a.sp != null ) {
				a.sp.x = sx - w;
				a.sp.y = sy - h;
				a.sp.visible = !a.hidden;
			}
		}
	}

	function hideVisual(a:Actor) {
		if( a.bit != null ) a.bit.visible = false;
		if( a.sp != null ) a.sp.visible = false;
	}

	function maxCols(ep:{ x:Int, y:Int, w:Int, h:Int, transp:Int, num:Int, base:Int }):Int {
		// 原版按图宽优先切满一行再换行; 复刻无源图尺寸 → 单行布局 (num 块横排)
		return ep.num;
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
	var vx:Int; var vy:Int; var vz:Int;
	var dx:Int; var dy:Int;
	var frame:Int;
	var wait:Int;
	var flip:Bool;
	var hidden:Bool;
	var gosubCount:Int; var gosubTarget:Int; var gosubRet:Int; var loopTarget:Int;
	var cur:Int;
	var kind:Int;
	var libSlot:Int;
	// 渐变
	var gxs:Int; var gys:Int; var gzs:Int; var gSteps:Int; var gClear:Int;
	var sp:Null<FighterSprite>;
	var bit:Null<h2d.Bitmap>;
	var bitFlip:Bool;
}
