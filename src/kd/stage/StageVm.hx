package kd.stage;

import kd.parsers.Types;
import kd.core.Rnd;

/**
 * 关卡机关脚本虚拟机运行时单体物件结构体
 * 对齐 IDA sub_48DD3C / sub_48CD23 / 432B 物件结构体
 */
class StageObjRuntime {
	public var id : Int;
	public var inst : StageObjInstance;
	public var pc : Int;
	public var initialPC : Int;
	public var waitTicks : Int;
	public var loopCounter : Int;
	public var loopTimer : Int;
	public var returnPC : Int;
	public var loopPC : Int;
	public var currentPat : Int;
	public var x : Float;
	public var y : Float;
	public var z : Float;
	public var isFlipped : Bool;
	public var flipX : Int = 0;
	public var flipY : Int = 0;
	public var flipZ : Int = 0;
	public var facing : Int = 1;
	public var vx : Int = 0;
	public var vy : Int = 0;
	public var vz : Int = 0;
	public var ax : Int = 0;
	public var ay : Int = 0;
	public var az : Int = 0;
	public var dx : Int = 0;
	public var dy : Int = 0;
	public var attackBox : Null<StageAttackBox>;
	/** 物件 +12 存活旗 (opcode 254 / sub_489F60 写 0 = 失效停绘停 VM) */
	public var alive : Bool = true;
	/** Opcode 42 subCmd1/3 写入物件 +238/+284/+313/+304/+344，可早于判定盒创建 */
	public var hitType : Int = 15;
	public var hitDamage : Int = 14;
	public var hitCooldown : Int = 120;
	public var hitGuardable : Bool = false;
	public var hitDefScale : Int = 0;
	public var cooldowns : Array<Int>;
	/** Opcode 4 碰撞跳表 dest PC，下标 = 脚本槽 1..7 减一；-1=未武装 (obj+172+8*j) */
	public var collisionSlots : Array<Int>;
	public var shadowOn : Bool = false;

	public function new(id:Int, inst:StageObjInstance, initialPC:Int, isFlipped:Bool) {
		this.id = id;
		this.inst = inst;
		this.initialPC = initialPC;
		this.pc = initialPC;
		this.waitTicks = 0;
		this.loopCounter = 0;
		this.loopTimer = 0;
		this.returnPC = 0;
		this.loopPC = initialPC;
		this.currentPat = -1;
		this.x = inst.x;
		this.y = inst.y;
		this.z = inst.z;
		this.isFlipped = isFlipped;
		this.flipX = isFlipped ? 1 : 0;
		this.facing = isFlipped ? -1 : 1;
		this.attackBox = null;
		this.cooldowns = [for( _ in 0...8 ) 0];
		this.collisionSlots = [for( _ in 0...7 ) -1];
		this.shadowOn = false;
		this.alive = true;
	}

	/** 2.5D 混排键 = live PosY 像素截断后再 ×100 (sub_474DD0 L57338 / sub_44325C L38172) */
	public inline function depthY():Float {
		return Math.floor(y) * 100.0;
	}
}

/**
 * 关卡机关脚本虚拟机 (Stage Script VM)
 * 解释执行 Stage*_Obj.txt 中的 #MOVE 字节码
 */
class StageVm {
	public var objects : Array<StageObjRuntime>;
	public var vars : Array<Int>;
	public var selectedArea : { minX:Int, minY:Int, maxX:Int, maxY:Int };

	var objData : StageObjData;
	var instructions : Array<StageMoveInstruction>;
	var labelPCs : Map<String, Int>;
	var map : Null<StageMap>;
	var onPlaySound : Null<(path:String)->Void>;

	public function new(objData:StageObjData, ?map:StageMap, ?onPlaySound:(path:String)->Void) {
		this.objData = objData;
		this.map = map;
		this.onPlaySound = onPlaySound;
		this.instructions = (objData.instructions != null) ? objData.instructions : [];
		this.labelPCs = (objData.labelPCs != null) ? objData.labelPCs : new Map();
		this.vars = [for( _ in 0...16 ) 0];
		this.selectedArea = { minX: 0, minY: 0, maxX: 0, maxY: 0 };
		this.objects = [];

		if( objData.instances != null ) {
			for( i in 0...objData.instances.length ) {
				var inst = objData.instances[i];
				var animName = inst.animName;
				var initPC = 0;
				if( animName != null && labelPCs.exists(animName) ) {
					initPC = labelPCs.get(animName);
				}
				// 仅 opcode 12/31（解析期 animFlips 或运行时）置镜像。
				// Stage02 *RIGHT 用切片 3/4/5（BMP 已是左柱镜像稿），C 不翻 +52；按名字 RIGHT 强制翻会把电弧方向翻反。
				var isFlipped = objData.animFlips != null && animName != null && objData.animFlips.get(animName) == true;

				var runtime = new StageObjRuntime(i, inst, initPC, isFlipped);
				objects.push(runtime);
			}
		}
	}

	inline function getArg(ins:StageMoveInstruction, idx:Int) : Int {
		if( idx >= ins.args.length ) return 0;
		if( ins.isVar != null && idx < ins.isVar.length && ins.isVar[idx] ) {
			var vIdx = ins.args[idx];
			if( vIdx >= 0 && vIdx < vars.length ) return vars[vIdx];
			return 0;
		}
		return ins.args[idx];
	}

	inline function jumpDest(ins:StageMoveInstruction, fallbackArg:Int, objPC:Int) : Int {
		if( ins.targetLabel != null ) return ins.targetPC != null ? ins.targetPC : 0;
		return getArg(ins, fallbackArg);
	}

	inline function labelPushed(ins:StageMoveInstruction) : Bool {
		return ins.argLabels != null && ins.argLabels.length > 0 && ins.argLabels[0] != null;
	}

	/** Opcode 31: arg0 控制 flipX (2=toggle, 3=不变, 否则 ==1 则置1/清0); arg1/arg2 控制 flipY/Z (1=toggle, 0=不变, 否则 ==3) */
	inline function applyFlipSpec(cur:Int, spec:Int, isArg0:Bool) : Int {
		if( isArg0 ) {
			if( spec == 2 ) return cur != 0 ? 0 : 1;
			if( spec == 3 ) return cur;
			return spec == 1 ? 1 : 0;
		}
		if( spec == 1 ) return cur != 0 ? 0 : 1;
		if( spec == 0 ) return cur;
		return spec == 3 ? 1 : 0;
	}

	function soundPathFor(seNo:Int) : Null<String> {
		if( objData.sounds != null ) {
			for( s in objData.sounds ) if( s.id == seNo ) return s.path;
		}
		return objData.soundPath;
	}

	function groundAt(x:Float, y:Float) : Int {
		if( map == null ) return 0;
		return map.groundPx(Std.int(x), Std.int(y));
	}

	/** Opcode 4 命中：跳 dest、卸槽、立即解释 (sub_48CD23 L69320 / sub_48DC76) */
	public function fireCollision(obj:StageObjRuntime, slot0:Int) : Bool {
		if( slot0 < 0 || slot0 >= obj.collisionSlots.length ) return false;
		var dest = obj.collisionSlots[slot0];
		if( dest < 0 ) return false;
		obj.pc = dest;
		obj.collisionSlots[slot0] = -1;
		obj.loopCounter = 0;
		obj.loopTimer = 0;
		obj.waitTicks = 0;
		interpret(obj);
		return true;
	}

	function runTerrainSlots(obj:StageObjRuntime, oldX:Float, oldY:Float, gOld:Int) : Bool {
		var any = false;
		var mapW = (map != null && map.stageW > 0) ? map.stageW : ((map != null && map.data != null) ? map.data.widthInTiles * 8 : 320);
		var mapH = (map != null) ? map.depthPx() : 48;
		var gNew = groundAt(obj.x, obj.y);
		var gNewX = groundAt(obj.x, oldY);
		var gNewY = groundAt(oldX, obj.y);
		var v5 = (obj.x <= 0 && obj.vx < 0) || (obj.x >= mapW && obj.vx > 0);
		var v4 = (obj.y <= 0 && obj.vy < 0) || (obj.y >= mapH && obj.vy > 0);
		var v3 = obj.vx != 0 && (gNewX - gOld) >= 8 && obj.z <= gNew;
		var v2 = obj.vy != 0 && (gNewY - gOld) >= 8 && obj.z <= gNew;
		var v1 = !v3 && !v2 && obj.vx != 0 && obj.vy != 0 && (gNew - gOld) >= 8 && obj.z <= gNew;
		for( j in 0...7 ) {
			if( obj.collisionSlots[j] < 0 ) continue;
			var fire = false;
			if( j != 0 || !v5 ) {
				if( j == 3 && v4 ) {
					obj.y = (obj.y > 0) ? (mapH - 0.01) : 0;
					fire = true;
				} else if( j == 4 && !v5 && (v3 || v1) ) {
					obj.x = 8 * Math.floor(obj.x / 8);
					if( obj.vx < 0 ) obj.x += 8;
					else if( obj.vx > 0 ) obj.x -= 0.01;
					fire = true;
				} else if( j == 5 && !v4 && (v2 || v1) ) {
					obj.y = 8 * Math.floor(obj.y / 8);
					if( obj.vy < 0 ) obj.y += 8;
					else if( obj.vy > 0 ) obj.y -= 0.01;
					fire = true;
				} else if( j == 1 ) {
					var g = (obj.x <= 0 || obj.x >= mapW || obj.y <= 0 || obj.y >= mapH) ? 0 : groundAt(obj.x, obj.y);
					if( obj.vz < 0 && obj.z <= g ) {
						obj.z = g;
						fire = true;
					}
				}
			} else {
				obj.x = (obj.x > 0) ? mapW : 0;
				fire = true;
			}
			if( fire ) {
				fireCollision(obj, j);
				any = true;
			}
		}
		return any;
	}

	/**
	 * 地雷条带隐藏同排 type=1 物件 (sub_488A07 L67241-67248)。
	 * obj.x/8 ∈ [leftTx-1, rightTx) 且 (objY−baseline)/8 == 行 → +12=0。
	 * -1 是为了左对齐 32px 贴图（伤害格从物件格+1 起）。
	 */
	public function hideType1InStrip(leftTx:Int, rightTx:Int, ty:Int, baseline:Int) {
		for( obj in objects ) {
			if( !obj.alive ) continue;
			if( obj.inst == null || obj.inst.type != 1 ) continue;
			var otx = Std.int(Math.floor(obj.x / 8));
			var oty = Std.int(Math.floor((obj.y - baseline) / 8));
			if( oty != ty ) continue;
			if( otx >= leftTx - 1 && otx < rightTx ) {
				obj.alive = false;
				obj.currentPat = -1;
			}
		}
	}

	/** 单逻辑 tick 更新 */
	public function update() {
		if( instructions.length == 0 || objects.length == 0 ) return;

		for( obj in objects ) {
			if( !obj.alive ) continue;
			for( i in 0...obj.cooldowns.length ) {
				if( obj.cooldowns[i] > 0 ) obj.cooldowns[i]--;
			}

			if( obj.loopTimer > 0 ) {
				obj.loopTimer--;
				if( obj.loopTimer == 0 ) {
					obj.loopCounter = 0;
					obj.pc = obj.returnPC + 1;
					obj.waitTicks = 0;
				}
			}

			var oldX = obj.x;
			var oldY = obj.y;
			var gOld = groundAt(oldX, oldY);
			obj.x += obj.vx / 100.0;
			obj.y += obj.vy / 100.0;
			obj.z += obj.vz / 100.0;
			obj.vx += obj.ax;
			obj.vy += obj.ay;
			obj.vz += obj.az;

			if( runTerrainSlots(obj, oldX, oldY, gOld) ) continue;

			if( obj.waitTicks > 0 ) {
				obj.waitTicks--;
				if( obj.waitTicks > 0 ) continue;
				obj.pc++;
			} else if( obj.waitTicks < 0 ) {
				continue;
			}

			interpret(obj);
		}
	}

	public function interpret(obj:StageObjRuntime) {
			var maxSteps = 40;
			while( maxSteps-- > 0 ) {
				if( obj.pc < 0 || obj.pc >= instructions.length ) break;
				var ins = instructions[obj.pc];

				switch( ins.opcode ) {
					case 2: // 2, col, row, rawTerrain, height, slope (sub_48A94C case 2u → sub_45612D → sub_488FA2 单格重推导; -1=跳过对应字段)
						if( map != null && map.data != null ) {
							map.rewriteCell(
								getArg(ins, 0),
								(ins.args.length > 1) ? getArg(ins, 1) : 0,
								(ins.args.length > 2) ? getArg(ins, 2) : -1,
								(ins.args.length > 3) ? getArg(ins, 3) : -1,
								(ins.args.length > 4) ? getArg(ins, 4) : -1
							);
						}
						obj.pc++;

					case 1: // 1, patIndex, waitTicks
						obj.currentPat = getArg(ins, 0);
						var dur = (ins.args.length > 1) ? getArg(ins, 1) : 1;
						obj.waitTicks = (dur == -1) ? -1 : ((dur > 0) ? dur : 1);
						break; // 挂起当前物件

					case 3: // (op, val) × up to 6 axes vx,vy,vz,ax,ay,az (sub_48A94C case 3u)
						{
							var axes = [obj.vx, obj.vy, obj.vz, obj.ax, obj.ay, obj.az];
							var ai = 0;
							var p = 0;
							while( p + 1 < ins.args.length && ai < 6 ) {
								var op = getArg(ins, p);
								var val = getArg(ins, p + 1);
								switch( op ) {
									case 0: // skip
									case 1: axes[ai] = val;
									case 2: axes[ai] = Std.int(axes[ai] * val / 100);
									case 3: axes[ai] += val;
									case 4: axes[ai] *= val;
									case 5:
										axes[ai] = val;
										if( (ai == 0 || ai == 3) && obj.flipX != 0 ) axes[ai] = -val;
									default:
								}
								ai++;
								p += 2;
							}
							obj.vx = axes[0]; obj.vy = axes[1]; obj.vz = axes[2];
							obj.ax = axes[3]; obj.ay = axes[4]; obj.az = axes[5];
						}
						obj.pc++;

					case 4: // 4, slot, destPC, ... 或 4,0,0 全清 (sub_48A94C L68454)
						{
							var a0 = getArg(ins, 0);
							var a1 = (ins.args.length > 1) ? getArg(ins, 1) : 0;
							if( a0 == 0 && a1 == 0 ) {
								for( s in 0...obj.collisionSlots.length ) obj.collisionSlots[s] = -1;
							} else {
								var p = 0;
								while( p + 1 < ins.args.length ) {
									var slot = getArg(ins, p);
									var dest = getArg(ins, p + 1);
									if( slot >= 1 && slot <= 7 ) obj.collisionSlots[slot - 1] = dest;
									p += 2;
								}
							}
						}
						obj.pc++;

					case 11: // 11, *LABEL, loopCount, [timeoutTicks]
						var targetPC = jumpDest(ins, 0, obj.pc);
						obj.returnPC = obj.pc;
						obj.loopPC = targetPC;
						obj.pc = targetPC;
						var base = labelPushed(ins) ? 1 : 0;
						obj.loopCounter = (ins.args.length > base) ? getArg(ins, base) : 1;
						obj.loopTimer = (ins.args.length > base + 1) ? getArg(ins, base + 1) : 0;

					case 12: // 12, dx, dy, flipMode (1=toggle 2=unflip 3=flip)
						obj.dx = getArg(ins, 0);
						obj.dy = (ins.args.length > 1) ? getArg(ins, 1) : 0;
						var flipMode = (ins.args.length > 2) ? getArg(ins, 2) : 0;
						if( flipMode == 1 ) obj.flipX = obj.flipX != 0 ? 0 : 1;
						else if( flipMode == 2 ) obj.flipX = 0;
						else if( flipMode == 3 ) obj.flipX = 1;
						obj.isFlipped = obj.flipX != 0;
						obj.facing = obj.flipX != 0 ? -1 : 1;
						obj.pc++;

					case 13: // 13, x, y, z, [isRel]
						var xVal = getArg(ins, 0);
						var yVal = (ins.args.length > 1) ? getArg(ins, 1) : 0;
						var zVal = (ins.args.length > 2) ? getArg(ins, 2) : 0;
						var isRel = (ins.args.length > 3) ? getArg(ins, 3) : 0;
						if( isRel == 1 ) {
							obj.x += xVal;
							obj.y += yVal;
							obj.z += zVal;
						} else {
							obj.x = xVal;
							obj.y = yVal;
							obj.z = zVal;
						}
						obj.pc++;

					case 16: // 16, ch, seNo, vol, pan, loop
						var ch = getArg(ins, 0);
						var seNo = (ins.args.length > 1) ? getArg(ins, 1) : 0;
						if( onPlaySound != null ) {
							if( ch == 0 ) {
								onPlaySound(kd.fighter.Fighter.seNameFor(seNo));
							} else {
								var path = soundPathFor(seNo);
								if( path != null ) onPlaySound(path);
							}
						}
						obj.pc++;

					case 17: // GOTO dest (label PC or vars[v])
						{
							var dest = jumpDest(ins, 0, obj.pc);
							if( dest != obj.pc ) obj.pc = dest;
							else obj.pc++;
						}

					case 23: // IF lhs op rhs dest
						{
							var lhs = getArg(ins, 0);
							var cmp = (ins.args.length > 1) ? getArg(ins, 1) : 0;
							var rhs = (ins.args.length > 2) ? getArg(ins, 2) : 0;
							var pass = switch( cmp ) {
								case 0: lhs == rhs;
								case 1: lhs != rhs;
								case 2: lhs < rhs;
								case 3: lhs > rhs;
								case 4: lhs <= rhs;
								case 5: lhs >= rhs;
								default: false;
							};
							if( pass ) {
								var dest = jumpDest(ins, 3, obj.pc);
								if( dest != obj.pc ) obj.pc = dest;
								else obj.pc++;
							} else obj.pc++;
						}

					case 22: // 22, varIdx, mode, param
						var vIdx = ins.args[0];
						var mode = (ins.args.length > 1) ? getArg(ins, 1) : 0;
						var param = (ins.args.length > 2) ? getArg(ins, 2) : 1;
						if( mode == 7 && param > 0 ) {
							if( vIdx >= 0 && vIdx < vars.length ) {
								vars[vIdx] = Rnd.n(Std.int(param));
							}
						}
						obj.pc++;

					case 24: // 24, varIdx, op, operand (operand 可为 *this+2 编译后的 PC)
						var vIdx = ins.args[0];
						var op = (ins.args.length > 1) ? ins.args[1] : 0;
						var val = (ins.targetLabel != null && ins.targetPC != null)
							? ins.targetPC
							: ((ins.args.length > 2) ? getArg(ins, 2) : 0);
						if( vIdx >= 0 && vIdx < vars.length ) {
							switch( op ) {
								case 0: vars[vIdx] = val;
								case 1: vars[vIdx] += val;
								case 2: vars[vIdx] -= val;
								case 3: vars[vIdx] *= val;
								case 4: if( val != 0 ) vars[vIdx] = Math.floor(vars[vIdx] / val);
								case 5: if( val != 0 ) vars[vIdx] = vars[vIdx] % val;
								default:
							}
						}
						obj.pc++;

					case 25: // 25, -1, targetId, *LABEL
						var targetId = (ins.args.length > 1) ? getArg(ins, 1) : 0;
						var tgtPC = (ins.targetLabel != null) ? (ins.targetPC != null ? ins.targetPC : 0) : -1;
						if( tgtPC >= 0 ) {
							for( other in objects ) {
								var oId = (other.inst.extra != null && other.inst.extra.length > 2) ? other.inst.extra[2] : -999;
								if( oId == targetId ) {
									other.pc = tgtPC;
									other.waitTicks = 0;
									other.loopCounter = 0;
									other.loopTimer = 0;
								}
							}
						}
						obj.pc++;

					case 28: // +92 影子开关 (sub_48A94C L68776)
						obj.shadowOn = getArg(ins, 0) != 0;
						obj.pc++;

					case 26: // 26, targetId
						var targetId = getArg(ins, 0);
						for( other in objects ) {
							var oId = (other.inst.extra != null && other.inst.extra.length > 2) ? other.inst.extra[2] : -999;
							if( oId == targetId ) {
								other.x = obj.x;
								other.y = obj.y;
								other.z = obj.z;
							}
						}
						obj.pc++;

					case 31: // flipX/Y/Z (sub_48A94C L68807)
						{
							var a0 = getArg(ins, 0);
							var a1 = (ins.args.length > 1) ? getArg(ins, 1) : 0;
							var a2 = (ins.args.length > 2) ? getArg(ins, 2) : 0;
							obj.flipX = applyFlipSpec(obj.flipX, a0, true);
							obj.flipY = applyFlipSpec(obj.flipY, a1, false);
							obj.flipZ = applyFlipSpec(obj.flipZ, a2, false);
							obj.isFlipped = obj.flipX != 0;
							obj.facing = obj.flipX != 0 ? -1 : 1;
						}
						obj.pc++;

					case 40: // 40, x1, y1, [prop, isRel, val] * N
						if( map != null && map.data != null && map.data.cells != null ) {
							var ax0 = getArg(ins, 0);
							var ay0 = (ins.args.length > 1) ? getArg(ins, 1) : 0;
							var x1:Int, y1:Int, x2:Int, y2:Int;
							if( ax0 == -1 && ay0 == -1 ) {
								x1 = selectedArea.minX;
								y1 = selectedArea.minY;
								x2 = selectedArea.maxX;
								y2 = selectedArea.maxY;
							} else {
								x1 = ax0; y1 = ay0; x2 = ax0; y2 = ay0;
							}
							if( x1 > x2 ) { var tmp = x1; x1 = x2; x2 = tmp; }
							if( y1 > y2 ) { var tmp = y1; y1 = y2; y2 = tmp; }

							var pIdx = 2;
							while( pIdx + 2 < ins.args.length ) {
								var prop = getArg(ins, pIdx);
								var isRel = getArg(ins, pIdx + 1);
								var val = getArg(ins, pIdx + 2);
								if( prop != 0 ) {
									for( cy in y1...(y2 + 1) ) {
										for( cx in x1...(x2 + 1) ) {
											var cell = map.cellAt(cx, cy);
											if( cell == null ) continue;
											switch( prop ) {
												case 4:
													cell.vx = (isRel == 1) ? cell.vx + val : val;
												case 5:
													cell.vy = (isRel == 1) ? cell.vy + val : val;
												case 6:
													cell.drawOmit = (isRel == 1) ? cell.drawOmit + val : val;
												case 10:
													cell.damageFloorId = (isRel == 1) ? cell.damageFloorId + val : val;
												case 11:
													if( isRel == 1 ) {
														cell.terrainType += val;
													} else if( val == 12 ) {
														cell.terrainType = 12;
														cell.hazardType = 12;
													} else {
														cell.terrainType = 1;
														cell.hazardType = 0;
													}
												default:
											}
										}
									}
								}
								pIdx += 3;
							}
						}
						obj.pc++;

					case 41: // 41, minX, minY, maxX, maxY
						selectedArea = {
							minX: getArg(ins, 0),
							minY: (ins.args.length > 1) ? getArg(ins, 1) : 0,
							maxX: (ins.args.length > 2) ? getArg(ins, 2) : 0,
							maxY: (ins.args.length > 3) ? getArg(ins, 3) : 0
						};
						obj.pc++;

					case 42: // 42, subCmd, ... (sub_48A94C L69037-69096)
						var subCmd = (ins.args.length > 0) ? getArg(ins, 0) : 0;
						if( subCmd == 0 ) {
							var mode = (ins.args.length > 1) ? getArg(ins, 1) : 0;
							if( mode == 0 ) {
								obj.attackBox = null;
							} else {
								var x1 = (ins.args.length > 2) ? getArg(ins, 2) : 0;
								var y1 = (ins.args.length > 3) ? getArg(ins, 3) : 0;
								var x2 = (ins.args.length > 4) ? getArg(ins, 4) : 0;
								var y2 = (ins.args.length > 5) ? getArg(ins, 5) : 0;
								var z1 = (ins.args.length > 6) ? getArg(ins, 6) : 0;
								var z2 = (ins.args.length > 7) ? getArg(ins, 7) : 0;
								obj.attackBox = {
									active: true,
									mode: mode,
									x1: x1, y1: y1, x2: x2, y2: y2, z1: z1, z2: z2,
									hitType: obj.hitType,
									damage: obj.hitDamage,
									cooldown: obj.hitCooldown,
									guardable: obj.hitGuardable,
									defScale: obj.hitDefScale
								};
							}
						} else if( subCmd == 1 ) {
							// 42, 1, a1(+224), hitType(+238), guardable(+304), defScale(+344), cd(+313), seCh, seNo
							obj.hitType = (ins.args.length > 2) ? getArg(ins, 2) : 15;
							obj.hitGuardable = (ins.args.length > 3) && getArg(ins, 3) != 0;
							obj.hitDefScale = (ins.args.length > 4) ? getArg(ins, 4) : 0;
							obj.hitCooldown = (ins.args.length > 5) ? getArg(ins, 5) : 120;
							if( obj.attackBox != null ) {
								obj.attackBox.hitType = obj.hitType;
								obj.attackBox.guardable = obj.hitGuardable;
								obj.attackBox.defScale = obj.hitDefScale;
								obj.attackBox.cooldown = obj.hitCooldown;
							}
						} else if( subCmd == 3 ) {
							var dmg = (ins.args.length > 1) ? getArg(ins, 1) : 14;
							obj.hitDamage = dmg;
							if( obj.attackBox != null ) {
								obj.attackBox.damage = dmg;
							}
						} else if( subCmd == 4 ) {
							if( getArg(ins, 1) == 1 ) {
								for( ci in 0...obj.cooldowns.length ) obj.cooldowns[ci] = 0;
							}
						}
						obj.pc++;

					case 255: // 255 (返回 / 循环)
						if( obj.loopCounter > 0 ) {
							if( obj.loopCounter != 255 ) obj.loopCounter--;
							if( obj.loopCounter > 0 ) {
								obj.pc = obj.loopPC;
							} else {
								obj.pc = obj.returnPC + 1;
							}
						} else {
							obj.pc = obj.initialPC;
						}

					default:
						obj.pc++;
				}
			}
	}
}
