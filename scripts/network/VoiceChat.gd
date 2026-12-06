extends Node

# ═══════════════════════════════════════════════════════
#  VoiceChat.gd  (Autoload)
#  Talk with your friends while you play — friend tables
#  only, browser version only (it uses the browser's own
#  calling technology, WebRTC, the same one video-call sites use).
#
#  • Nobody is ever connected without saying yes: each player
#    chooses on the table page, and the browser then asks for
#    microphone permission itself.
#  • Audio goes straight between the players' browsers. The
#    game server only passes the short "how to reach me"
#    messages between people at the same table who turned
#    voice on — it never hears anything.
# ═══════════════════════════════════════════════════════

signal state_changed     # Joined / left / muted / error / who's in voice
signal levels_changed    # Speaking levels updated (a few times a second)

const MAX_SIGNAL_SIZE : int = 16000
const SPEAKING_LEVEL  : float = 0.035   # Mic level that counts as "speaking"
# Public servers that help browsers find each other. Some mobile networks also
# need a relay (TURN) server — add one here if calls fail to connect for some people.
const ICE_SERVERS := [ { "urls": ["stun:stun.l.google.com:19302", "stun:stun1.l.google.com:19302"] } ]

var choice  : String = ""      # "" = not asked yet, "yes", "no" (for this session)
var joined  : bool = false     # My mic is in the call
var asking  : bool = false     # Waiting for the browser's permission prompt
var muted   : bool = false
var error   : String = ""
var members : Array = []       # Peer ids in voice at my table (from the server)
var levels  : Dictionary = {}  # peer id -> speaking level (0..1); my own under my id

var _js_ready := false
var _poll := 0.0


# ── WHERE VOICE IS AVAILABLE ────────────────────────────
static func supported() -> bool:
	return OS.has_feature("web")

# Voice is for friend tables on a hosted server (not open tables with strangers)
func available() -> bool:
	return NetworkManager.is_client() and NetworkManager.dedicated and not NetworkManager.table_open \
		and NetworkManager.table_code != ""

func is_member(peer: int) -> bool:
	return members.has(peer)

func is_speaking(peer: int) -> bool:
	return float(levels.get(peer, 0.0)) > SPEAKING_LEVEL


# ── PLAYER CHOICES ──────────────────────────────────────
func turn_on() -> void:
	choice = "yes"
	error = ""
	if not supported() or not available() or joined or asking:
		state_changed.emit()
		return
	_load_js()
	asking = true
	JavaScriptBridge.eval("window.marriageVoice.join()", true)   # Browser asks for the mic
	state_changed.emit()


func turn_off() -> void:
	choice = "no"
	_stop(true)


func set_muted(on: bool) -> void:
	muted = on
	if _js_ready:
		JavaScriptBridge.eval("window.marriageVoice.setMuted(%s)" % ("true" if on else "false"), true)
	state_changed.emit()


# Called by NetworkManager when we leave a table / lose the connection
func reset() -> void:
	_stop(false)
	members = []


func _stop(tell_server: bool) -> void:
	var was := joined or asking
	if _js_ready:
		JavaScriptBridge.eval("window.marriageVoice.leave()", true)
	joined = false
	asking = false
	levels = {}
	if was and tell_server and NetworkManager.is_client():
		_req_voice.rpc_id(1, false)
	state_changed.emit()


# ── EVERY FRAME (client) ────────────────────────────────
func _process(delta: float) -> void:
	if not _js_ready or not (joined or asking):
		return
	_poll += delta
	if _poll < 0.12:
		return
	_poll = 0.0
	var raw : Variant = JavaScriptBridge.eval("window.marriageVoice.poll()", true)
	var st : Variant = JSON.parse_string(str(raw)) if raw != null else null
	if not st is Dictionary:
		return
	if asking:
		match str(st.get("state", "")):
			"on":
				asking = false
				joined = true
				set_muted(muted)
				_req_voice.rpc_id(1, true)
				state_changed.emit()
			"error":
				asking = false
				error = _explain(str(st.get("err", "")))
				state_changed.emit()
		return
	# Connection messages for the other players → through the server
	for m in st.get("out", []):
		var data := str(m.get("data", ""))
		if data.length() <= MAX_SIGNAL_SIZE:
			_signal.rpc_id(1, int(m.get("to", 0)), data)
	var lv : Dictionary = {}
	var raw_levels : Dictionary = st.get("levels", {})
	for k in raw_levels:
		lv[int(k)] = float(raw_levels[k])
	lv[NetworkManager.my_peer_id()] = 0.0 if muted else float(st.get("me", 0.0))
	levels = lv
	levels_changed.emit()


func _explain(err: String) -> String:
	match err:
		"NotAllowedError", "SecurityError":
			return "Microphone blocked. Allow the microphone for this site in your browser settings, then try again."
		"NotFoundError":
			return "No microphone found on this device."
		"NotReadableError":
			return "Your microphone is being used by another app."
		"unsupported":
			return "This browser can't do voice chat."
	return "Couldn't start voice chat (%s)." % err


# ── SERVER SIDE ─────────────────────────────────────────
# Tell everyone at a table who is in voice
func send_members(t) -> void:
	if not NetworkManager.is_host():
		return
	var list : Array = []
	for pid in t.voice:
		if t.lobby.has(pid):
			list.append(pid)
	for pid in t.lobby:
		if pid != 1:
			_members.rpc_id(pid, list)


@rpc("any_peer", "reliable")
func _req_voice(on: bool) -> void:
	if not NetworkManager.is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	var t = NetworkManager._table_of(id)
	if t == null or t.open:
		return
	if on:
		t.voice[id] = true
	else:
		t.voice.erase(id)
	send_members(t)


# Pass a connection message to another player at the same table (both in voice)
@rpc("any_peer", "reliable")
func _signal(to: int, data: String) -> void:
	if not NetworkManager.is_host() or data.length() > MAX_SIGNAL_SIZE:
		return
	var from := multiplayer.get_remote_sender_id()
	var t = NetworkManager._table_of(from)
	if t == null or t.open or not t.voice.has(from) or not t.voice.has(to) or not t.lobby.has(to):
		return
	_relay.rpc_id(to, from, data)


# ── CLIENT SIDE ─────────────────────────────────────────
@rpc("authority", "reliable")
func _members(list: Array) -> void:
	members = list
	if joined and _js_ready:
		JavaScriptBridge.eval("window.marriageVoice.sync(%s, %d)" % [JSON.stringify(list), NetworkManager.my_peer_id()], true)
	state_changed.emit()


@rpc("authority", "reliable")
func _relay(from: int, data: String) -> void:
	if joined and _js_ready:
		JavaScriptBridge.eval("window.marriageVoice.signal(%d, %s)" % [from, JSON.stringify(data)], true)


# ── THE BROWSER PART (WebRTC) ───────────────────────────
func _load_js() -> void:
	if _js_ready:
		return
	JavaScriptBridge.eval(JS.replace("__ICE__", JSON.stringify(ICE_SERVERS)), true)
	_js_ready = true


const JS := """
window.marriageVoice = (function () {
  var V = { state: 'off', err: '', stream: null, peers: {}, out: [], muted: false, ctx: null, myAn: null };
  var ICE = __ICE__;
  function send(to, msg) { V.out.push({ to: to, data: JSON.stringify(msg) }); }
  function analyser(stream) {
    try {
      var src = V.ctx.createMediaStreamSource(stream);
      var an = V.ctx.createAnalyser(); an.fftSize = 512; src.connect(an); return an;
    } catch (e) { return null; }
  }
  function level(an) {
    if (!an) return 0;
    var d = new Uint8Array(an.fftSize); an.getByteTimeDomainData(d);
    var s = 0; for (var i = 0; i < d.length; i++) { var v = (d[i] - 128) / 128; s += v * v; }
    return Math.sqrt(s / d.length);
  }
  function closePeer(id) {
    var p = V.peers[id]; if (!p) return;
    try { p.pc.close(); } catch (e) {}
    if (p.audio) { p.audio.srcObject = null; if (p.audio.parentNode) p.audio.parentNode.removeChild(p.audio); }
    delete V.peers[id];
  }
  function makePeer(id) {
    var pc = new RTCPeerConnection({ iceServers: ICE });
    var p = { pc: pc, audio: null, an: null, pending: [] };
    V.peers[id] = p;
    V.stream.getTracks().forEach(function (t) { pc.addTrack(t, V.stream); });
    pc.onicecandidate = function (e) { if (e.candidate) send(id, { t: 'ice', c: e.candidate }); };
    pc.ontrack = function (e) {
      if (!p.audio) {
        p.audio = document.createElement('audio');
        p.audio.autoplay = true; p.audio.setAttribute('playsinline', '');
        p.audio.style.display = 'none'; document.body.appendChild(p.audio);
      }
      p.audio.srcObject = e.streams[0];
      var pr = p.audio.play(); if (pr && pr.catch) pr.catch(function () {});
      p.an = analyser(e.streams[0]);
    };
    return p;
  }
  function flush(p) {
    var list = p.pending; p.pending = [];
    list.forEach(function (c) { p.pc.addIceCandidate(c).catch(function () {}); });
  }
  V.join = function () {
    V.err = ''; V.state = 'asking';
    if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia || !window.RTCPeerConnection) {
      V.state = 'error'; V.err = 'unsupported'; return;
    }
    try { V.ctx = V.ctx || new (window.AudioContext || window.webkitAudioContext)(); V.ctx.resume(); } catch (e) {}
    navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true }, video: false })
      .then(function (s) {
        if (V.state !== 'asking') { s.getTracks().forEach(function (t) { t.stop(); }); return; }
        V.stream = s; V.myAn = analyser(s); V.setMuted(V.muted); V.state = 'on';
      })
      .catch(function (e) { V.state = 'error'; V.err = (e && e.name) || 'error'; });
  };
  V.leave = function () {
    Object.keys(V.peers).forEach(closePeer);
    if (V.stream) { V.stream.getTracks().forEach(function (t) { t.stop(); }); V.stream = null; }
    V.out = []; V.state = 'off';
  };
  V.setMuted = function (m) {
    V.muted = m;
    if (V.stream) V.stream.getAudioTracks().forEach(function (t) { t.enabled = !m; });
  };
  // Who's in voice now: connect to new people (the lower id calls), drop people who left
  V.sync = function (ids, me) {
    if (V.state !== 'on') return;
    var want = {}; ids.forEach(function (id) { if (id !== me) want[id] = true; });
    Object.keys(V.peers).forEach(function (id) { if (!want[id]) closePeer(id); });
    Object.keys(want).forEach(function (k) {
      var id = Number(k);
      if (!V.peers[id] && me < id) {
        var p = makePeer(id);
        p.pc.createOffer().then(function (o) { return p.pc.setLocalDescription(o); })
          .then(function () { send(id, { t: 'offer', sdp: p.pc.localDescription }); });
      }
    });
  };
  V.signal = function (id, json) {
    if (V.state !== 'on') return;
    var m = JSON.parse(json); var p = V.peers[id];
    if (m.t === 'offer') {
      if (p) closePeer(id);
      p = makePeer(id);
      p.pc.setRemoteDescription(m.sdp)
        .then(function () { flush(p); return p.pc.createAnswer(); })
        .then(function (a) { return p.pc.setLocalDescription(a); })
        .then(function () { send(id, { t: 'answer', sdp: p.pc.localDescription }); });
    } else if (m.t === 'answer' && p) {
      p.pc.setRemoteDescription(m.sdp).then(function () { flush(p); });
    } else if (m.t === 'ice' && p) {
      if (p.pc.remoteDescription) p.pc.addIceCandidate(m.c).catch(function () {});
      else p.pending.push(m.c);
    }
  };
  V.poll = function () {
    var lv = {};
    Object.keys(V.peers).forEach(function (id) { lv[id] = level(V.peers[id].an); });
    var out = V.out; V.out = [];
    return JSON.stringify({ state: V.state, err: V.err, me: level(V.myAn), levels: lv, out: out });
  };
  return V;
})();
"""
