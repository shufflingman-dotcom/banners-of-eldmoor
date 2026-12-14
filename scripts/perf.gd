class_name Perf
## Frame-rate helpers for the web build.

## Phones report 3 physical pixels per CSS pixel, which means drawing over nine times as many
## pixels as a 1x screen for no visible gain on a painted map. Capping at 2 keeps text crisp and
## cuts the GPU's work by more than half on those phones.
const MAX_PIXEL_RATIO := 2.0

static var _done := false


static func setup() -> void:
	if _done:
		return
	_done = true
	if OS.has_feature("web"):
		# Godot re-reads window.devicePixelRatio every frame, so capping the getter is enough.
		JavaScriptBridge.eval("""
			(function () {
				var d = Object.getOwnPropertyDescriptor(window, 'devicePixelRatio')
					|| Object.getOwnPropertyDescriptor(Window.prototype, 'devicePixelRatio');
				if (!d || !d.get) { return; }
				Object.defineProperty(window, 'devicePixelRatio', {
					configurable: true,
					get: function () { return Math.min(d.get.call(window), %s); }
				});
				window.dispatchEvent(new Event('resize'));
			})();
		""" % MAX_PIXEL_RATIO, true)
