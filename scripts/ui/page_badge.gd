class_name PageBadge
extends RefCounted
## The "Powered by Netlify" badge, which Netlify lays over the bottom right
## corner of the web page.  What sits in that corner moves up above it.

## Tests set this: pretend a badge this high (page pixels) is there.
static var pretend := 0.0


## How much of the bottom (in the UI's own units) the badge takes, 0 = none.
static func height(ui: Control) -> float:
	var part := 0.0  # of the page's height
	if pretend > 0.0:
		part = pretend / ui.get_window().size.y
	elif OS.has_feature("web"):
		part = float(JavaScriptBridge.eval("(function () { var b = document.getElementById('nl-badge-frame'); return b ? b.getBoundingClientRect().height / window.innerHeight : 0; })()", true))
	return clampf(part, 0.0, 0.3) * ui.get_viewport_rect().size.y


## Keeps `side` (anchored to the bottom) clear of it, `gap` from the bottom
## otherwise.  The badge comes a moment after the page, so it looks again.
static func avoid(side: Control, gap: float) -> void:
	var place := func(): side.offset_bottom = -maxf(gap, height(side))
	if not side.is_node_ready():
		side.ready.connect(place)
	if not OS.has_feature("web") and pretend <= 0.0:
		return
	var again := Timer.new()
	again.wait_time = 1.0
	again.autostart = true
	again.timeout.connect(place)
	side.add_child(again)
