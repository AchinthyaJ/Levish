// Hyprland compatibility helpers for >= 0.57 (Lua dispatchers / hyprctl eval)
// and < 0.57 (Hyprlang dispatchers / hyprctl --batch keyword).
.pragma library

var versionInfo = { major: 0, minor: 57, patch: 0, useLua: true, known: false }

function parseVersion(text) {
    const raw = String(text || "").trim()
    if (!raw) return null

    let candidate = raw
    if (raw.charAt(0) === "{") {
        try {
            const obj = JSON.parse(raw)
            candidate = String(obj.version || obj.tag || obj.branch || "")
        } catch (e) {
            candidate = raw
        }
    }

    const m = /v?(\d+)\.(\d+)(?:\.(\d+))?/.exec(candidate)
    if (!m) return null

    const major = parseInt(m[1], 10)
    const minor = parseInt(m[2], 10)
    const patch = m[3] !== undefined ? parseInt(m[3], 10) : 0
    const useLua = major > 0 || minor >= 57
    return { major: major, minor: minor, patch: patch, useLua: useLua, known: true }
}

function setVersionFromOutput(text) {
    const parsed = parseVersion(text)
    if (parsed) versionInfo = parsed
    return versionInfo
}

function _useLua(overrideUseLua) {
    return overrideUseLua !== undefined ? !!overrideUseLua : !!versionInfo.useLua
}

function dispatchFocusWorkspace(wid, overrideUseLua) {
    const id = Number(wid)
    if (_useLua(overrideUseLua)) {
        return "hl.dsp.focus({ workspace = " + id + " })"
    }
    return "workspace " + id
}

function dispatchFocusWindow(addr, overrideUseLua) {
    if (_useLua(overrideUseLua)) {
        return 'hl.dsp.focus({ window = "address:' + addr + '" })'
    }
    return "focuswindow address:" + addr
}

function dispatchCloseWindow(addr, overrideUseLua) {
    if (_useLua(overrideUseLua)) {
        return 'hl.dsp.window.close({ window = "address:' + addr + '" })'
    }
    return "closewindow address:" + addr
}

function dispatchMoveWindow(addr, workspaceId, overrideUseLua) {
    const ws = Number(workspaceId)
    if (_useLua(overrideUseLua)) {
        return 'hl.dsp.window.move({ workspace = ' + ws + ', window = "address:' + addr + '", follow = false })'
    }
    return "movetoworkspacesilent " + ws + ",address:" + addr
}

function dispatchSetFloating(addr, wantFloating, overrideUseLua) {
    if (_useLua(overrideUseLua)) {
        return 'hl.dsp.window.float({ action = "' + (wantFloating ? "set" : "unset") + '", window = "address:' + addr + '" })'
    }
    return (wantFloating ? "setfloating" : "settiled") + " address:" + addr
}

function dispatchSetOpacity(addr, opacity, overrideUseLua) {
    if (_useLua(overrideUseLua)) {
        return 'hl.dsp.window.set_prop({ prop = "opacity", value = ' + opacity + ', window = "address:' + addr + '" })'
    }
    return "setprop address:" + addr + " opacity " + opacity
}

function blurCommand(on, blurLayers, noBlurLayers, overrideVersion) {
    const v = overrideVersion || versionInfo
    const useLua = !!v.useLua

    if (useLua) {
        const blurCfg = on
            ? 'hl.config({ decoration = { blur = { enabled = true, variant = "kawase", size = 11, passes = 4, vibrancy = 0.38, vibrancy_darkness = 0.08, contrast = 1.06, brightness = 0.94, noise = 0.011, new_optimizations = true, popups = false } } })'
            : 'hl.config({ decoration = { blur = { variant = "kawase", size = 7, passes = 4, vibrancy = 0.1696, vibrancy_darkness = 0.0, contrast = 0.8916, brightness = 1.0, noise = 0.0117, popups = false } } })'
        const rules = blurLayers.map(r => on
            ? 'hl.layer_rule({ name = "' + r.name + '", match = { namespace = "' + r.ns + '" }, blur = true, ignore_alpha = 0.02 })'
            : 'hl.layer_rule({ name = "' + r.name + '", match = { namespace = "' + r.ns + '" }, blur = false })'
        ).concat(noBlurLayers.map(r =>
            'hl.layer_rule({ name = "' + r.name + '", match = { namespace = "' + r.ns + '" }, blur = false })'
        )).join("; ")
        return ["hyprctl", "eval", blurCfg + "; " + rules]
    }

    const cmds = on
        ? [
            "keyword decoration:blur:enabled true",
            "keyword decoration:blur:size 11",
            "keyword decoration:blur:passes 4",
            "keyword decoration:blur:vibrancy 0.38",
            "keyword decoration:blur:vibrancy_darkness 0.08",
            "keyword decoration:blur:contrast 1.06",
            "keyword decoration:blur:brightness 0.94",
            "keyword decoration:blur:noise 0.011",
            "keyword decoration:blur:new_optimizations true",
            "keyword decoration:blur:popups false"
        ]
        : [
            "keyword decoration:blur:size 7",
            "keyword decoration:blur:passes 4",
            "keyword decoration:blur:vibrancy 0.1696",
            "keyword decoration:blur:vibrancy_darkness 0.0",
            "keyword decoration:blur:contrast 0.8916",
            "keyword decoration:blur:brightness 1.0",
            "keyword decoration:blur:noise 0.0117",
            "keyword decoration:blur:popups false"
        ]

    // Hyprland 0.53+ uses `blur on, match:namespace <ns>`, older uses `blur,<ns>`.
    const modernLayerRules = (v.major > 0) || (v.major === 0 && v.minor >= 53)
    for (let i = 0; i < blurLayers.length; i++) {
        const ns = blurLayers[i].ns
        if (modernLayerRules) {
            if (on) {
                cmds.push("keyword layerrule blur on, match:namespace " + ns)
                cmds.push("keyword layerrule ignore_alpha 0.02, match:namespace " + ns)
            } else {
                cmds.push("keyword layerrule blur off, match:namespace " + ns)
            }
        } else {
            if (on) {
                cmds.push("keyword layerrule blur," + ns)
                cmds.push("keyword layerrule ignorealpha 0.02," + ns)
            } else {
                cmds.push("keyword layerrule unset," + ns)
            }
        }
    }
    for (let i = 0; i < noBlurLayers.length; i++) {
        const ns = noBlurLayers[i].ns
        cmds.push(modernLayerRules
            ? ("keyword layerrule blur off, match:namespace " + ns)
            : ("keyword layerrule unset," + ns))
    }

    return ["hyprctl", "--batch", cmds.join(" ; ")]
}
