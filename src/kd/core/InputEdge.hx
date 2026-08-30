package kd.core;

/**
 * 逻辑 60Hz 定步下的按键沿缓冲。
 * hxd.Key.isPressed 只在按键事件后的那一个渲染帧为真 (hxd/Key.hx: keyPressed[code]==frameCount+1);
 * 逻辑 tick 与渲染帧解耦后 (144Hz 屏平均每 ~2.4 个渲染帧才 tick 一次), 直接查询会丢掉
 * 落在非 tick 帧上的按键。这里在 Window 事件层捕获"新按下"沿, 逻辑 tick 内统一消费。
 */
class InputEdge {

	static var pending:Map<Int, Bool> = new Map();
	static var downState:Map<Int, Bool> = new Map();
	static var registered = false;

	/** 本逻辑 tick 内新按下的键码 (改键顺序捕获用, endTick 清空) */
	public static var pressedCodes:Array<Int> = [];
	/** 本逻辑 tick 内新松开的键码 (改键按下→松开写表用, endTick 清空) */
	public static var releasedCodes:Array<Int> = [];

	public static function init() {
		if( registered ) return;
		registered = true;
		hxd.Window.getInstance().addEventTarget(onEvent);
	}

	static function onEvent(e:hxd.Event) {
		switch( e.kind ) {
			case EKeyDown:
				// 与 hxd.Key.ALLOW_KEY_REPEAT=false 一致: 过滤 OS 自动重复, 只保留真按下沿
				if( downState.get(e.keyCode) == true ) return;
				downState.set(e.keyCode, true);
				pending.set(e.keyCode, true);
				pressedCodes.push(e.keyCode);
			case EKeyUp:
				downState.set(e.keyCode, false);
				releasedCodes.push(e.keyCode);
			default:
		}
	}

	/** 逻辑 tick 内查询 (替代 hxd.Key.isPressed); 同一 tick 内可多次查询同一键 */
	public static function pressed(code:Int):Bool {
		return pending.get(code) == true;
	}

	/** 每个逻辑 tick 结束后调用: 清空已消费/未消费的沿 */
	public static function endTick() {
		for( k in pending.keys() ) pending.set(k, false);
		if( pressedCodes.length > 0 ) pressedCodes = [];
		if( releasedCodes.length > 0 ) releasedCodes = [];
	}
}
