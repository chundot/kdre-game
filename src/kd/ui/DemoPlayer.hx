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
 * DemoPlayer — 剧情演示脚本引擎 (KD/Demo/*.txt)。
 * 支持: #INIT(LoadBmp/LoadCharGraphic/EntryPat) #PUT #MOVE #STRING #SOUND
 * MOVE 命令宽容解释 (1=等待, 14=帧, 20=平移, 18=动画组, 8=闪烁, 254=循环, 255=结束)。
 * 字幕按序号顺序自动推进 (#STRING 10+ 行)。
 */
class DemoPlayer extends h2d.Object {

	var root:h2d.Object;

	// 资源
	var bgTile:h2d.Tile;
	var bgBmp:h2d.Bitmap;
	var bodyTile:h2d.Tile;                 // LoadCharGraphic 的 Body
	var cgFrames:Array<CharGraphicFrame> = [];
	var tpPatterns:Array<TilePattern> = [];
	var spritePats:Array<{ x:Int, y:Int, w:Int, h:Int, flip:Int, num:Int }> = [];

	// 精灵
	var demos:Array<DemoSprite> = [];

	// 字幕
	var stringLines:Array<{ id:Int, text:String }> = [];
	var curString:String = "";
	var stringTimer = 0;
	var stringIdx = 0;
	var dialog:h2d.Object;
	var dialogText:h2d.Text;

	// 脚本执行
	var scriptName:String;
	var nextScript:Null<String> = null;
	var inMove = false;
	var moveTick = 0;
	var done = false;
	public var onDone:Void->Void = null;

	var bgmStarted = false;

	public function new(scriptName:String, ?parent:h2d.Object) {
		super(parent);
		this.scriptName = scriptName;
		root = this;

		// 对话框
		dialog = new h2d.Object(this);
		var g = new h2d.Graphics(dialog);
		g.beginFill(0x000000, 0.7);
		g.drawRect(20, 350, 600, 110);
		g.endFill();
		g.lineStyle(2, 0xffffff, 0.9);
		g.drawRect(20, 350, 600, 110);
		dialogText = UiKit.text("", 36, 366, dialog, 0xffffff, 20);
		dialog.visible = false;
	}

	public function loadAndStart() {
		trace('[DEMO] 加载脚本 $scriptName');
		Kd.loadText('Demo/$scriptName.txt', t -> {
			if( t == null ) {
				trace('[DEMO] 脚本不存在: $scriptName');
				finish();
				return;
			}
			parse(t);
			trace('[DEMO] 解析完成: bg=' + bgPath + ' cg=' + cgPath + ' 精灵=' + demos.length + ' 字幕=' + stringLines.length + ' move行=' + (moveSeq != null ? moveSeq.lines.length : 0));
			loadAssetsAndStart();
		});
	}

	function parse(text:String) {
		var section = "";
		var current:String = null;
		for( raw in text.split("\n") ) {
			var line = StringTools.trim(raw);
			if( line == "" ) continue;
			if( StringTools.startsWith(line, "//") ) continue;
			switch( line ) {
				case "#INIT": section = "INIT"; continue;
				case "#PUT": section = "PUT"; continue;
				case "#MOVE": section = "MOVE"; continue;
				case "#STRING": section = "STRING"; continue;
				case "#SOUND": section = "SOUND"; continue;
				case "#INITEND", "#PUTEND", "#MOVEEND", "#STRINGEND", "#SOUNDEND":
					section = "";
					if( line == "#MOVEEND" ) inMove = false;
					continue;
				default:
			}
			var parts = line.split(",").map(StringTools.trim);
			var clean = [for( p in parts ) if( p.length > 0 ) p];
			if( clean.length == 0 ) continue;

			switch( section ) {
				case "INIT":
					switch( clean[0] ) {
						case "LoadBmp":
							// 背景 (延迟到 loadAssetsAndStart 加载)
							bgPath = join(clean[1]);
						case "LoadCharGraphic":
							// LoadCharGraphic, idx, body.bmp, TP.dat, CG.dat, ...
							bodyPath = join(clean[2]);
							tpPath = join(clean[3]);
							cgPath = join(clean[4]);
						case "EntryPat":
							if( clean.length >= 6 ) {
								spritePats.push({
									x: pi(clean[1]), y: pi(clean[2]),
									w: pi(clean[3]), h: pi(clean[4]),
									flip: pi(clean[5]), num: Std.int(Math.max(1, pi(clean.length > 6 ? clean[6] : "1")))
								});
							}
						case "CopyPalettes":
						default:
					}
				case "PUT":
					// 层, x, y, ?, *NAME, [dx, dy, anim]
					if( clean.length >= 5 ) {
						var name = StringTools.replace(clean[4], "*", "");
						demos.push({
							name: name,
							x: pi(clean[1]), y: pi(clean[2]),
							screenX: 0, screenY: 0,
							pat: 0, wait: 0, hidden: false, layer: pi(clean[0]),
							animTick: 0, animIdx: 0, animGroup: 0, animCount: 0, animErr: 0,
							sp: null, bit: null
						});
					}
				case "MOVE":
					if( StringTools.startsWith(line, "*") ) {
						// 新序列: *NAME, ...首参数
						if( moveSeq != null && moveSeq.lines.length > 0 ) {
							moveSeqs.push(moveSeq);
						}
						moveSeq = { name: StringTools.replace(clean[0], "*", ""), lines: [], wi: 0, wl: 0 };
						clean.shift();
						// 首行参数并入命令流
						if( clean.length > 0 ) moveSeq.lines.push(clean);
						inMove = true;
					} else if( inMove && moveSeq != null ) {
						moveSeq.lines.push(clean);
					}
				case "STRING":
					if( clean.length >= 2 ) {
						var id = pi(clean[0]);
						if( id < 10 ) {
							// 0-9: 资源行 (BGM/背景)
							if( stringBgm == null && StringTools.endsWith(clean[1].toLowerCase(), ".wav") ) {
								stringBgm = clean[1];
							}
						} else {
							stringLines.push({ id: id, text: clean[1] });
						}
					}
				case "SOUND":
				default:
			}
		}
		if( moveSeq != null && moveSeq.lines.length > 0 ) {
			moveSeqs.push(moveSeq);
		}
		// 构建顺序执行队列 (指令流: * 行切换目标精灵)
		for( seq in moveSeqs ) {
			var d = demoSprite(seq.name);
			if( d == null ) continue;
			playQueue.push({ sp: d, lines: seq.lines, wi: 0 });
		}
		trace('[DEMO] 序列数: ' + moveSeqs.length + ' 队列: ' + playQueue.length);
		stringLines.sort((a, b) -> a.id - b.id);
	}

	// ---- 资源 ----
	var bgPath:String = null;
	var bodyPath:String = null;
	var tpPath:String = null;
	var cgPath:String = null;
	var stringBgm:String = null;
	var moveSeq:{ name:String, lines:Array<Array<String>>, wi:Int, wl:Int };
	var moveSeqs:Array<{ name:String, lines:Array<Array<String>>, wi:Int, wl:Int }> = [];
	var playQueue:Array<{ sp:DemoSprite, lines:Array<Array<String>>, wi:Int }> = [];
	var pendingLoads = 0;

	static inline function join(p:String):String {
		return StringTools.replace(p, "\\", "/");
	}

	static inline function pi(s:String):Int {
		var n = Std.parseInt(s);
		return n == null ? 0 : n;
	}

	function loadAssetsAndStart() {
		pendingLoads = 0;
		var onOne = function() {
			pendingLoads--;
			if( pendingLoads <= 0 ) {
				buildScene();
				startMove();
			}
		};
		// 背景
		if( bgPath != null ) {
			pendingLoads++;
			Kd.load(bgPath, b -> Bmp.parse(b), bmp -> {
				if( bmp != null ) {
					bgTile = Bmp2Tile.get('demo_bg', bmp, bmp.palette, -1);
					bgBmp = new h2d.Bitmap(bgTile, this);
				}
				onOne();
			});
		}
		// 角色库
		if( bodyPath != null && cgPath != null && tpPath != null ) {
			pendingLoads += 3;
			Kd.load(bodyPath, b -> Bmp.parse(b), bmp -> {
				if( bmp != null ) bodyTile = Bmp2Tile.get('demo_body', bmp, bmp.palette, 0);
				onOne();
			});
			Kd.load(tpPath, b -> TilePat.parse(b), tp -> { tpPatterns = tp; onOne(); });
			Kd.load(cgPath, b -> CharGraphic.parse(b), cg -> { cgFrames = cg; onOne(); });
		}
		// 若无需加载的资源
		if( pendingLoads == 0 ) {
			buildScene();
			startMove();
		}
		// BGM
		if( stringBgm != null ) {
			var wav = StringTools.replace(stringBgm, "\\", "/");
			var idx = wav.lastIndexOf("/");
			if( idx >= 0 ) {
				var name = wav.substr(idx + 1);
				if( StringTools.endsWith(name.toLowerCase(), ".wav") ) name = name.substr(0, name.length - 4);
				SoundBank.playBgm(name);
			}
		}
	}

	function buildScene() {
		// 每个 PUT 精灵: 有 CG 库则用 FighterSprite, 否则 EntryPat 切片
		for( d in demos ) {
			if( cgFrames.length > 0 && bodyTile != null && tpPatterns.length > 0 ) {
				var sp = new FighterSprite(this);
				sp.bodyTile = bodyTile;
				sp.faceTile = null;
				sp.headTile = null;
				sp.patterns = tpPatterns;
				d.sp = sp;
				d.pat = 0;
				applyFrame(d);
			} else {
				var bmp = new h2d.Bitmap(null, this);
				d.bit = bmp;
			}
			d.screenX = d.x;
			d.screenY = d.y + 64;
			updateSprite(d);
		}
	}

	function applyFrame(d:DemoSprite) {
		if( d.sp != null && d.pat >= 0 && d.pat < cgFrames.length ) {
			d.sp.setFrame(cgFrames[d.pat]);
		}
	}

	function updateSprite(d:DemoSprite) {
		if( d.sp != null ) {
			d.sp.x = d.screenX;
			d.sp.y = d.screenY;
			d.sp.visible = !d.hidden;
		}
		if( d.bit != null ) {
			if( d.pat >= 0 && d.pat < spritePats.length ) {
				var p = spritePats[d.pat];
				d.bit.tile = bgTile.sub(p.x, p.y, p.w, p.h);
				d.bit.x = d.screenX;
				d.bit.y = d.screenY;
				d.bit.scaleX = p.flip < 0 ? -1 : 1;
				d.bit.visible = !d.hidden;
			} else {
				d.bit.visible = false;
			}
		}
	}

	// ---- MOVE 执行器 ----
	function startMove() {
		moveTick = 0;
		for( d in demos ) {
			d.wait = 0;
			d.animTick = 0;
			d.animIdx = 0;
		}
	}

	function demoSprite(name:String):DemoSprite {
		for( d in demos ) {
			if( d.name == name ) return d;
		}
		return null;
	}

	public function tick() {
		moveTick++;
		processMove();
		// 动画组自动循环 (18 组: 每 8 ticks 在组内推进)
		for( d in demos ) {
			if( d.animGroup > 0 && d.animCount > 0 ) {
				if( moveTick % 8 == 0 ) {
					d.animIdx = (d.animIdx + 1) % d.animCount;
					d.pat = d.animGroup + d.animIdx;
					applyFrame(d);
					updateSprite(d);
				}
			}
		}
		// 字幕
		updateStrings();
	}

	// ================= MOVE 命令执行器 =================
	function processMove() {
		if( playQueue.length == 0 || done ) {
			// 队列空 → 等待字幕播完
			if( done ) finish();
			return;
		}
		var cur = playQueue[0];
		var d = cur.sp;
		if( d.wait > 0 ) { d.wait--; return; }
		var lines = cur.lines;
		if( cur.wi >= lines.length ) {
			playQueue.shift();
			return;
		}
		var line = lines[cur.wi];
		if( line == null || line.length == 0 ) {
			cur.wi++;
			return;
		}
		var code = pi(line[0]);
		switch( code ) {
			case 1: // 等待: 1, -1, T
				var T = line.length > 2 ? pi(line[2]) : 1;
				d.wait = Std.int(Math.max(1, T - 1));
				cur.wi++;
			case 14: // 帧: 14, N
				d.pat = pi(line[1]);
				d.animGroup = 0;
				d.animCount = 0;
				applyFrame(d);
				updateSprite(d);
				cur.wi++;
			case 20: // 平移: 20, X, Y
				d.screenX += pi(line[1]);
				d.screenY += (line.length > 2 ? pi(line[2]) : 0);
				updateSprite(d);
				cur.wi++;
			case 18: // 动画组: 18, count, ?, ?, base
				d.animCount = Std.int(Math.max(1, pi(line[1])));
				d.animGroup = pi(line.length > 4 ? line[4] : line[1]);
				d.animIdx = 0;
				cur.wi++;
			case 8, 9, 10, 15, 16, 19: // 效果类: 忽略
				cur.wi++;
			case 254: // 循环回当前序列段首
				cur.wi = 0;
			case 255: // 段结束 → 下一序列
				playQueue.shift();
			default:
				cur.wi++;
		}
	}

	function updateStrings() {
		if( stringLines.length == 0 || done ) return;
		if( dialog.visible ) {
			stringTimer--;
			if( stringTimer <= 0 ) {
				stringIdx++;
				if( stringIdx >= stringLines.length ) {
					dialog.visible = false;
					return;
				}
				showString(stringLines[stringIdx]);
			}
		} else {
			// 延迟启动文本 (等 120 ticks)
			if( moveTick > 120 ) {
				stringIdx = 0;
				showString(stringLines[0]);
			}
		}
	}

	function showString(line:{id:Int, text:String}) {
		var t = line.text;
		// \w[NNN] → 延长显示, $n → 忽略, \s[n] → 音效
		var wait = 220;
		var re = ~/\\w\[(\d+)\]/;
		if( re.match(t) ) {
			var v = Std.parseInt(re.matched(1));
			if( v != null ) wait += v;
		}
		t = ~/\\w\[\d+\]/g.replace(t, "");
		t = ~/\$[0-9]+/g.replace(t, "");
		t = ~/\\s\[\d+\]/g.replace(t, "");
		t = ~/\\n/g.replace(t, "\n");
		dialogText.text = t;
		dialog.visible = true;
		stringTimer = wait;
	}

	function finish() {
		done = true;
		dialog.visible = false;
		if( onDone != null ) onDone();
	}
}

/** 演示精灵 */
typedef DemoSprite = {
	name:String,
	x:Int, y:Int,
	screenX:Float, screenY:Float,
	pat:Int,
	wait:Int,
	hidden:Bool,
	layer:Int,
	animTick:Int,
	animIdx:Int,
	animGroup:Int,
	animCount:Int,
	animErr:Int,
	sp:Null<FighterSprite>,
	bit:Null<h2d.Bitmap>
}