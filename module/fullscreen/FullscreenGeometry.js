// Match the existing native windowsMove curve, without moving the real window.
function clamp(v,lo,hi) { return Math.max(lo,Math.min(hi,v)) }
function mix(a,b,t) { return a+(b-a)*t }
function smooth(a,b,value) {
    const t=clamp((value-a)/(b-a),0,1)
    return t*t*(3-2*t)
}
function standard(value) {
    const t=clamp(value,0,1)
    if (t===0 || t===1) return t
    let low=0,high=1
    for (let i=0;i<15;++i) {
        const u=(low+high)/2
        const x=0.6*(1-u)*(1-u)*u+u*u*u
        if (x<t) low=u; else high=u
    }
    const u=(low+high)/2
    return u*u*(3-2*u)
}

// Screen-local rectangles and workspace identities.
function relativeRect(x,y,w,h,screen) {
    return {l:clamp(x-screen.x,0,screen.width),t:clamp(y-screen.y,0,screen.height),
        r:clamp(x+w-screen.x,0,screen.width),b:clamp(y+h-screen.y,0,screen.height)}
}
// Canonical identity shared with Lua. JSON from Hyprland 0.57.2 has no
// workspace.id for special/named workspaces. Prefer address over internal id.
function workspaceKey(ws) {
    if (ws === undefined || ws === null) return ""
    if (typeof ws === "string" || typeof ws === "number") {
        const value=String(ws)
        return value && value!=="0" && value!=="NaN" && value!=="undefined" ? value : ""
    }
    const selector=String(ws.addressable_name || ws.address || "")
    const name=String(ws.name || "")
    const id=ws.id===undefined || ws.id===null || ws.id==="" ? NaN : Number(ws.id)
    if (ws.special===true || ws.type==="special" || /^special(?::|$)/.test(selector)
        || /^special(?::|$)/.test(name) || isSpecialId(id)) {
        if (/^special(?::|$)/.test(selector)) return selector
        if (/^special(?::|$)/.test(name)) return name
        if (selector || name) return "special:"+(selector || name)
        return Number.isInteger(id) ? String(id) : ""
    }
    if (selector && selector!=="0") return selector
    if (Number.isInteger(id) && id>0) return String(id)
    if (name) return /^(?:name:|[1-9]\d*$)/.test(name) ? name : "name:"+name
    return ""
}
function isSpecialWorkspace(key,name) {
    return isSpecialId(key) || /^special(?::|$)/.test(String(key||""))
        || /^special(?::|$)/.test(String(name||""))
}
function encodeWorkspace(key) { return encodeURIComponent(String(key)).replace(/%3A/gi,":") }
function decodeWorkspace(value) {
    try { return workspaceKey(decodeURIComponent(value)) } catch (_) { return "" }
}
function changedRect(a,b,tolerance=2) {
    return Math.max(Math.abs(a.l-b.l),Math.abs(a.t-b.t),Math.abs(a.r-b.r),Math.abs(a.b-b.b))>tolerance
}

// Shared Lua/QML event format.
function parse(message,screen) {
    const p=String(message).split(",")
    if (![12,13,14,17].includes(p.length) || !["uwu-fullscreen-enter","uwu-fullscreen-prepare",
        "uwu-fullscreen-exit","uwu-fullscreen-prepare-exit"].includes(p[0])
        || !/^[0-9a-f]+$/i.test(p[1]) || p[2]!==screen.name || p.slice(3).some(v=>!v.trim())) return null
    const ws=decodeWorkspace(p[3])
    const n=p.slice(4).map(Number)
    if (!ws || ws==="21" || !n.every(Number.isFinite)) return null
    const [x,y,w,h,tx,ty,tw,th]=n
    if (!(screen.width>0 && screen.height>0) || Math.min(w,h,tw,th)<8) return null
    const kind=p[0].includes("exit")?"exit":"enter"
    const prepare=p[0].includes("prepare")
    const special=n[11]===1 || isSpecialWorkspace(ws)
    const from=relativeRect(x,y,w,h,screen),to=relativeRect(tx,ty,tw,th,screen)
    if (Math.min(from.r-from.l,from.b-from.t,to.r-to.l,to.b-to.t)<8 || !changedRect(from,to)) return null
    return {address:p[1].toLowerCase(),workspace:ws,from:from,to:to,
        lag:clamp(n[8]||0,0,400),token:Number.isSafeInteger(n[9])&&n[9]>0?n[9]:0,
        special:special,
        prepare:prepare,kind:kind}
}

// Animation geometry: native curve, aperture, rope flight and retraction.
function aperture(state,width,height,progress) {
    if (!state) return {l:0,t:0,r:width,b:height}
    const e=standard(progress)
    return {l:mix(state.from.l,state.to.l,e),t:mix(state.from.t,state.to.t,e),
        r:mix(state.from.r,state.to.r,e),b:mix(state.from.b,state.to.b,e)}
}
function flight(elapsed,duration) {
    return 1-Math.pow(1-clamp(elapsed/Math.max(1,duration),0,1),2.4)
}
function blurAlpha(elapsed,p,kind,snap) {
    // Exit shade remains until the restore is complete; then dissolve it.
    return kind==="exit" ? 1-smooth(0,1,snap)
        : (0.18+0.82*smooth(0,55,elapsed))*(1-smooth(0.91,1,p))
}
function ropeAlpha(elapsed,p,kind,snap) {
    return kind==="exit" ? 1-smooth(0.62,1,snap)
        : (0.2+0.8*smooth(0,40,elapsed))*(1-smooth(0.94,1,p))
}
function visualAlpha(elapsed,p,kind,snap) {
    return kind==="exit" ? 1-smooth(0,0.75,snap)
        : (0.18+0.82*smooth(0,55,elapsed))*(1-smooth(0.91,1,p))
}
function cornerPoint(rect,index) {
    // Exact aperture corners: no damage, shake, or displaced rope endpoints.
    return {x:index%2?rect.r:rect.l,y:index>=2?rect.b:rect.t}
}
function pointMix(a,b,t) { return {x:mix(a.x,b.x,t),y:mix(a.y,b.y,t)} }
function split(c,t) {
    const a=pointMix(c[0],c[1],t),b=pointMix(c[1],c[2],t),d=pointMix(c[2],c[3],t)
    const e=pointMix(a,b,t),f=pointMix(b,d,t),g=pointMix(e,f,t)
    return [[c[0],a,e,g],[g,f,d,c[3]]]
}
function segment(c) {
    return {sx:c[0].x,sy:c[0].y,c1x:c[1].x,c1y:c[1].y,c2x:c[2].x,c2y:c[2].y,
        x:c[3].x,y:c[3].y,length:Math.hypot(c[3].x-c[0].x,c[3].y-c[0].y)}
}
function rope(anchor,corner,shot,p,elapsed,width,height,kind,snap) {
    const activeShot=kind==="exit"?1:shot
    const sx=anchor.x,sy=anchor.y,x=mix(sx,corner.x,activeShot),y=mix(sy,corner.y,activeShot)
    const dx=x-sx,dy=y-sy,length=Math.hypot(dx,dy)
    const horizontal=Math.abs(dx)/Math.max(1,length)
    // One smooth static sag, scaled by length. No separate oscillation.
    const slack=Math.min(135,length*0.22)*(0.35+0.65*horizontal)*(0.35+0.65*smooth(0.78,1,activeShot))
    const px=t=>clamp(sx+dx*t,0,width),py=t=>clamp(sy+dy*t+4*t*(1-t)*slack,0,height)
    const c=[{x:sx,y:sy},{x:px(0.30),y:py(0.30)},{x:px(0.72),y:py(0.72)},{x:x,y:y}]
    let main=segment(c),tail=null
    if (kind==="exit" && snap>0) {
        // Break from the WINDOW CORNER, not the middle of the rope.
        // The main rope retracts from the window back to the screen corner,
        // while a tiny stub stays attached to the window and dissolves.
        const recoil=smooth(0,1,snap)
        const keep=clamp(1-recoil,0,1)
        main=segment(split(c,keep)[0])
        const stubLength=mix(0.05,0.0,recoil)
        const stubStart=clamp(1-stubLength,0,1)
        tail=segment(split(c,stubStart)[1])
    }
    main.tail=tail
    return main
}

// Native event fallback and workspace visibility.
function normalAddress(value) { return String(value||"").toLowerCase().replace(/^0x/,"") }
function actualFullscreen(info) {
    const mode=Number(info?.fullscreen ?? info?.fullscreenClient)
    return mode===2 || mode===3
}
function isSpecialId(id) { return Number(id)>=-99 && Number(id)<=-2 }
function specialEvent(name,data,previous) {
    const p=String(data).split(",")
    const v2=name==="activespecialv2"
    if (p.length<(v2?3:2)) return null
    const output=p[p.length-1]
    const wsName=p.slice(v2?1:0,-1).join(",")
    if (!output) return null
    const selector=v2?p[0]:wsName
    if (!selector && !wsName) return {output:output,value:{address:"",name:"",id:null,type:"special"}}
    // v2: 0.57 sends WORKSPACEADDRESS, not WORKSPACEID. Accept the older
    // numeric event as well; derive its canonical name from the name field.
    const numeric=/^-?\d+$/.test(selector)
    const old=previous[output]
    const id=numeric?Number(selector):old?.name===wsName?old.id:null
    const address=/^special(?::|$)/.test(selector)?selector
        : workspaceKey({type:"special",name:wsName||selector,id:id})
    return {output:output,value:{address:address,name:wsName||address,id:id,type:"special"}}
}
function workspaceMatches(key,normal,special,name) {
    const value=workspaceKey(key)
    if (!value || value==="21") return false
    if (workspaceKey(normal)===value) return true
    if (!special) return false
    const opened=workspaceKey(special)
    if (opened && opened===value) return true
    // Old negative workspace IDs were not stable. Only accept a direct
    // name/id match for legacy events, never an unrelated visible scratchpad.
    return isSpecialId(value) && !!opened
        && ((special.id!==null && special.id!==undefined && String(special.id)===value)
            || (!!name && workspaceKey({name:name,type:"special"})===opened))
}
function clientBox(info,screen,workspace) {
    if (!info || info.mapped===false || info.hidden===true || !Array.isArray(info.at) || !Array.isArray(info.size)
        || info.at.length<2 || info.size.length<2 || workspaceKey(info.workspace)!==workspaceKey(workspace)) return null
    const [x,y,w,h]=[info.at[0],info.at[1],info.size[0],info.size[1]].map(Number)
    if (![x,y,w,h].every(Number.isFinite)||Math.min(w,h)<8) return null
    const full=actualFullscreen(info)
    const key=workspaceKey(workspace)
    const special=isSpecialWorkspace(key,info.workspace?.name)
    return {output:screen.name,workspace:key,monitorId:info.monitor??null,x:x,y:y,w:w,h:h,full:full,special:special}
}
function nativeMessage(clients,previous,screens,activeAddress,lag,kind) {
    const candidates=[]
    for (const info of clients) {
        const a=normalAddress(info.address),b=previous[a]
        if (!b || b.full===(kind==="enter") || (!b.special && b.monitorId!==null && b.monitorId!==undefined
            && info.monitor!==undefined && Number(b.monitorId)!==Number(info.monitor))) continue
        const screen=screens.find(s=>s.name===b.output)
        if (!screen) continue
        const next=clientBox(info,screen,b.workspace)
        if (!next || next.full!==(kind==="enter")) continue
        const message=["uwu-fullscreen-"+kind,a,b.output,encodeWorkspace(b.workspace),b.x,b.y,b.w,b.h,
            next.x,next.y,next.w,next.h,clamp(Number(lag)||0,0,400),0,0,next.special?1:0,0].join(",")
        if (parse(message,screen)) candidates.push({a:a,message:message})
    }
    return candidates.find(c=>c.a===normalAddress(activeAddress))?.message
        || (candidates.length===1?candidates[0].message:"")
}
