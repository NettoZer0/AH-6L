const $ = id => document.getElementById(id);
const icon = name => `<svg aria-hidden="true"><use href="#${name}"/></svg>`;
const palette = ['#65e3be','#67b6ff','#ffb66a','#ba9dff','#ff8fa3','#e6d774','#75cfdb'];
const ids = Object.keys(bank.channels);
for (const id of ids) if (!labels[id]) labels[id] = id;
const colors = Object.fromEntries(Object.keys(labels).map((id,i) => [id,palette[i%palette.length]]));
const transport = new Transport();
const storageKey = 'ah6l-sound-v1-' + bank.fingerprint;
const fresh = () => ({scene:'open_hover', speed:50, master:-6, db:{}, layouts:{}});
const number = (v, min, max) => Number.isFinite(v) && v >= min && v <= max;
const known = id => typeof id === 'string' && Object.hasOwn(bank.channels,id);
const signed = v => (v > 0 ? '+' : '') + v.toFixed(1);
const factor = v => String(Number(v.toFixed(6)));
const clock = seconds => {
  const tenths = Math.floor(seconds * 10 + .00001);
  return `00:${String(Math.floor(tenths/10)).padStart(2,'0')}.${tenths%10}`;
};
let state = fresh(), layout, original = false, storageOK = true;
let focusGroup = null;
let undo = [], redo = [], heldPeak = 0, toastTimer;
function notify(message) {
  $('toast').textContent = message;
  $('toast').hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { $('toast').hidden = true; }, 3600);
}
const layoutKey = (id,speed) => hasGripSpeed(id) ? id+speed : id;
function checked(data) {
  const require = ok => { if (!ok) throw new Error('Invalid or incompatible AH-6L mix file.'); };
  require(data?.format === 'AH-6L sound mix 1');
  if (data.fingerprint !== bank.fingerprint) throw new Error('This mix uses a different version of the sound library.');
  const s = data.session;
  require(typeof s?.scene === 'string' && Object.hasOwn(scenes,s.scene) && speeds.includes(s.speed)
    && number(s.master,-48,6));
  for (const dict of [s.db,s.layouts]) require(dict && Object.getPrototypeOf(dict) === Object.prototype);
  for (const [id,v] of Object.entries(s.db)) require(known(id) && number(v,-48,12));
  for (const [key, scene] of Object.entries(s.layouts)) {
    const sceneId = Object.keys(scenes).find(id => speeds.some(v => key === layoutKey(id,v)));
    require(sceneId);
    const speed = speeds.find(v => key === layoutKey(sceneId,v));
    const {length, tracks} = arrangement(sceneId,speed);
    require(scene.length === length && scene.tracks && Object.getPrototypeOf(scene.tracks) === Object.prototype);
    for (const list of [scene.solo,scene.mute]) require(Array.isArray(list) &&
      list.length <= ids.length && list.every(id => known(id) && Object.hasOwn(scene.tracks,id)));
    for (const [id,events] of Object.entries(scene.tracks)) {
      require(known(id) && Array.isArray(events) && events.length > 0 && events.length <= 32);
      const preset = tracks[id]?.[0];
      for (const c of events) {
        require(number(c.start,0,length-.0001) && number(c.duration,0,length) &&
          number(c.level,0,3) && number(c.pitch,.05,2) && number(c.endPitch,.05,2) &&
          (c.filtered===undefined || number(c.filtered,0,1)));
        if (c.automated) {
          const curve = bank.presets[sceneId]?.curves[id];
          require(c.automated===true && curve && c.duration===curve.length/20);
        }
        // A Lua mix change can leave the sample fingerprint unchanged.
        // Only generated preset clips carry a filtered level; added clips
        // and user trims are independent of the sounder's base levels.
        if (preset?.filtered!==undefined && c.filtered!==undefined && !shots.has(id)) {
          c.level = preset.level;
          c.filtered = preset.filtered;
        }
      }
    }
  }
  return s;
}
function mixFile() {
  const gains = {};
  for (const id of ids) {
    const base = bank.channels[id].gain, db = state.db[id] || 0;
    gains[`AH6L_${id}.sdef`] = {base, trim_dB:db, gain:db ? Number((base*linear(db)).toFixed(10)) : base};
  }
  return {format:'AH-6L sound mix 1', fingerprint:bank.fingerprint, gains, session:state};
}
function save() {
  try {
    localStorage.setItem(storageKey, JSON.stringify(mixFile()));
    storageOK = true;
  } catch { storageOK = false; }
  $('saved').textContent = storageOK ? 'Saved locally' : 'Export to save';
  $('saved').classList.toggle('warn',!storageOK);
  $('undoBtn').disabled = !undo.length;
  $('redoBtn').disabled = !redo.length;
  const n = Object.keys(state.db).length;
  $('changes').textContent = n ? `${n} gain change${n===1?'':'s'} · Review` : 'No gain changes';
  $('changes').classList.toggle('dirty',n>0);
}
function remember() {
  undo.push(JSON.stringify(state));
  if (undo.length > 60) undo.shift();
  redo = [];
}
function restore(from,to) {
  if (!from.length) return;
  to.push(JSON.stringify(state));
  state = JSON.parse(from.pop());
  original = false;
  refreshScene(true);
}
const sceneKey = () => layoutKey(state.scene,state.speed);
function channelGain(id, preview = false) {
  if (!preview && (layout.mute.includes(id) || (layout.solo.length && !layout.solo.includes(id)))) return 0;
  // A common monitor pad keeps relative levels across all flight presets.
  const monitor = bank.presets[state.scene] ? linear(-27) : 1;
  return monitor * bank.channels[id].gain * (original ? 1 : linear(state.db[id] || 0));
}
function setSlider(input,v) {
  input.value = v;
  input.style.setProperty('--fill',`${100*(v-input.min)/(input.max-input.min)}%`);
  input.setAttribute('aria-valuetext',signed(v)+' dB');
}
function updateChannel(id) {
  const row = $('row-'+id);
  if (!row) return;
  const db = original ? 0 : state.db[id] || 0;
  const gain = bank.channels[id].gain * linear(db);
  row.querySelector('.factor').textContent = '×' + gain.toFixed(3);
  row.querySelector('.factor').title = `Effective SDEF gain ${factor(gain)} · Original ${bank.channels[id].gain}`;
  const field = row.querySelector('.db');
  if (document.activeElement !== field) field.value = db.toFixed(1);
  setSlider(row.querySelector('input[type=range]'),db);
  for (const mode of ['mute','solo']) row.querySelector('.'+mode).setAttribute('aria-pressed',layout[mode].includes(id));
  row.classList.toggle('inactive',!channelGain(id));
}
function sync() {
  $('original').setAttribute('aria-pressed',original);
  $('edited').setAttribute('aria-pressed',!original);
  setSlider($('volume'),state.master);
  $('masterValue').textContent = signed(state.master)+' dB';
  for (const id of transport.tracks.keys()) updateChannel(id);
  for (const el of $('linked').children) {
    const values = members(el.dataset.group).map(id=>original ? 0 : state.db[id] || 0);
    el.querySelector('output').textContent = new Set(values).size===1 ? signed(values[0]) : 'Mixed';
  }
  transport.refresh();
  save();
}
function trim(id,value) {
  const db = clamp(Math.round(value*10)/10,-48,12);
  if (db) state.db[id] = db;
  else delete state.db[id];
}
function adjust(id,value) {
  original = false;
  trim(id,value);
  sync();
}
function members(group) {
  return linked[group].filter(id=>transport.tracks.has(id));
}
function nudge(group,step) {
  const names=members(group);
  const next=names.map(id=>(state.db[id] || 0)+step);
  if (next.some(v=>!number(v,-48,12))) return notify('A linked fader has reached its limit.');
  remember();
  original=false;
  names.forEach((id,i)=>trim(id,next[i]));
  sync();
}
function filterRows(group) {
  focusGroup=group;
  const visible=group ? members(group) : [...transport.tracks.keys()];
  for (const id of transport.tracks.keys()) $('row-'+id).hidden=!visible.includes(id);
  for (const el of $('linked').children) {
    el.querySelector('.groupName').setAttribute('aria-pressed',el.dataset.group===group);
  }
  $('trackCount').textContent=group ? `${visible.length} of ${transport.tracks.size} · Show all` :
    `${visible.length} track${visible.length===1?'':'s'}`;
  $('trackCount').disabled=!group;
  $('trackArea').scrollTop=0;
  drawTimeline();
}
function presetControls() {
  const preset=bank.presets[state.scene];
  $('views').hidden=$('linked').hidden=!preset;
  $('linked').replaceChildren();
  if (!preset) return;
  for (const button of $('views').children) button.setAttribute('aria-pressed',button.value===preset.view);
  for (const group of Object.keys(linked)) {
    const names=members(group);
    if (!names.length) continue;
    const box=document.createElement('div');
    box.dataset.group=group;
    box.innerHTML=`<button aria-label="Lower ${group} by 1 dB" title="−1 dB on ${names.length} tracks">−</button>
      <button class="groupName" aria-pressed="false" title="Show ${group} tracks · all layers keep playing">${group}<output></output></button>
      <button aria-label="Raise ${group} by 1 dB" title="+1 dB on ${names.length} tracks">+</button>`;
    box.firstElementChild.onclick=()=>nudge(group,-1);
    box.lastElementChild.onclick=()=>nudge(group,1);
    box.querySelector('.groupName').onclick=()=>filterRows(focusGroup===group ? null : group);
    $('linked').append(box);
  }
}
function bindSlider(el,reset,callback) {
  let editing=false;
  el.oninput = () => {
    if (!editing) remember();
    editing = true;
    callback(el.valueAsNumber);
  };
  el.onchange = el.onblur = () => { editing=false; };
  el.ondblclick = () => { remember(); callback(reset); };
}
function drawLibrary() {
  const query = $('search').value.trim().toLowerCase();
  const groups = $('groups');
  const previous = new Set([...groups.querySelectorAll('details[open]')].map(el => el.dataset.group));
  const scroll = groups.scrollTop;
  groups.replaceChildren();
  const unsorted = ids.filter(id => !library.some(g => Object.hasOwn(g[2],id)));
  const all = [...library,['Other','wave',Object.fromEntries(unsorted.map(id=>[id,id]))]];
  let count=0;
  for (const [title,symbol,items] of all) {
    const matches = Object.keys(items).filter(id => known(id) &&
      `${title} ${labels[id]} AH6L_${id} ${bank.channels[id].sample}`.toLowerCase().includes(query));
    if (!matches.length) continue;
    count += matches.length;
    const group = document.createElement('details');
    group.dataset.group = title;
    const firstGroup=bank.presets[state.scene] ? 'Engine' : 'Throttle';
    group.open = !!query || previous.has(title) || (!previous.size && title===firstGroup);
    group.innerHTML = `<summary>${icon(symbol)}${title}<small>${matches.length}</small>${icon('chevron')}</summary>`;
    for (const id of matches) {
      const item = document.createElement('div');
      const added = !!layout.tracks[id];
      item.className='item';
      item.innerHTML = `<button data-preview="${id}" title="Audition AH6L_${id} · ${shots.has(id)?'one shot':'loop'}" aria-label="Audition ${labels[id]}">${icon('play')}<span>${labels[id]}</span></button>
        <button class="${added?'added':''}" title="${added?'Show track':'Add to scene'}" aria-label="${added?'Show':'Add'} ${labels[id]}">${icon(added?'check':'plus')}</button>`;
      item.lastElementChild.onclick = () => {
        document.body.classList.remove('showLibrary');
        if (!added) {
          remember();
          const time = transport.time();
          layout.tracks[id] = [cue(shots.has(id) && time < layout.length-.15 ? time : 0)];
          refreshScene(true);
        }
        const row = $('row-'+id);
        if (row.hidden) filterRows(null);
        row.scrollIntoView({block:'nearest'});
        row.animate([{filter:'brightness(1.7)'},{filter:'brightness(1)'}],{duration:650});
      };
      group.append(item);
    }
    groups.append(group);
  }
  if (!count) groups.innerHTML = '<p class="empty">No matching sounds</p>';
  $('count').textContent = count;
  groups.scrollTop = query ? 0 : scroll;
  updateTransport();
}
function removeTrack(id) {
  remember();
  delete layout.tracks[id];
  for (const mode of ['mute','solo']) layout[mode]=layout[mode].filter(v=>v!==id);
  refreshScene(true);
}
function makeRow(id) {
  const row=document.createElement('div');
  row.className='track';
  row.id='row-'+id;
  row.style.setProperty('--color',colors[id]);
  const label = labels[id];
  row.innerHTML=`<div class="strip">
    <div class="channelTitle"><button data-preview="${id}" title="Audition this sample alone" aria-label="Preview ${label}">${icon('play')}</button>
    <strong title="AH6L_${id}.sdef">${label}</strong><span class="factor"></span>
    <button class="remove" title="Remove from scene" aria-label="Remove ${label}">${icon('close')}</button></div>
    <div class="fader">
      <button class="mute" title="Mute" aria-label="Mute ${label}">M</button>
      <button class="solo" title="Solo" aria-label="Solo ${label}">S</button>
      <input type="range" min="-48" max="12" step=".1" aria-label="${label} trim dB">
      <input class="db" type="number" step=".1" min="-48" max="12" aria-label="${label} value dB" title="Gain change in dB">
    </div><div class="trackMeter" title="Track peak · −72 to 0 dBFS before master"><i></i></div>
    </div><div class="lane"><canvas></canvas></div>`;
  row.querySelector('.remove').onclick=()=>removeTrack(id);
  for (const mode of ['mute','solo']) row.querySelector('.'+mode).onclick=()=>{
    remember();
    const selected = layout[mode];
    layout[mode] = selected.includes(id) ? selected.filter(v=>v!==id) : [...selected,id];
    sync();
  };
  bindSlider(row.querySelector('[type=range]'),0,v=>adjust(id,v));
  const db=row.querySelector('.db');
  db.onchange=()=>{
    if (Number.isFinite(db.valueAsNumber)) { remember(); adjust(id,db.valueAsNumber); }
    db.value=(original ? 0 : state.db[id] || 0).toFixed(1);
  };
  db.onkeydown=e=>{ if(e.key==='Enter') db.blur(); };
  const lane=row.querySelector('.lane');
  lane.title='Click to seek · Drag a clip to move it' + (shots.has(id)?' · Double-click empty space to add a hit':'');
  lane.onpointerdown=e=>beginDrag(e,lane,id);
  lane.ondblclick=e=>{
    if (!shots.has(id)) return;
    const time=locate(e,lane);
    if (clipAt(id,time)!==-1 || time>=layout.length-.02) return;
    if (layout.tracks[id].length>=32) return notify('Maximum 32 hits per track.');
    remember();
    layout.tracks[id].push(cue(time));
    refreshScene(true);
  };
  lane.oncontextmenu=e=>{
    const index=clipAt(id,locate(e,lane));
    if (index<0) return;
    e.preventDefault();
    if (layout.tracks[id].length===1) return removeTrack(id);
    remember();
    layout.tracks[id].splice(index,1);
    refreshScene(true);
  };
  return row;
}
function refreshScene(preserve=false) {
  const resume = preserve && transport.playing;
  transport.stop();
  const pos = preserve ? transport.position : 0;
  const scroll = preserve ? $('trackArea').scrollTop : 0;
  layout = state.layouts[sceneKey()] ??= {...arrangement(state.scene,state.speed), mute:[],solo:[]};
  transport.length=layout.length;
  transport.position=pos<layout.length ? pos : 0;
  transport.tracks.clear();
  $('sceneName').textContent=scenes[state.scene];
  $('scene').value=state.scene;
  $('speedBlock').hidden=!hasGripSpeed(state.scene);
  $('sceneNote').textContent='Preview arrangement';
  const preset=bank.presets[state.scene];
  $('sceneNote').hidden=hasGripSpeed(state.scene) || !!preset;
  for (const el of $('speed').children) el.setAttribute('aria-pressed',Number(el.value)===state.speed);
  $('duration').textContent=clock(layout.length);
  $('ruler').setAttribute('aria-valuemax',layout.length);
  const rows=$('rows');
  rows.replaceChildren();
  for (const [id,events] of Object.entries(layout.tracks)) {
    const row=makeRow(id);
    const track=renderTrack(id,events,layout.length,preset?.curves[id]);
    track.meter=row.querySelector('.trackMeter i');
    transport.tracks.set(id,track);
    rows.append(row);
  }
  const n=transport.tracks.size;
  focusGroup=null;
  $('trackCount').disabled=true;
  $('trackCount').textContent=`${n} track${n===1?'':'s'}`;
  $('playBtn').disabled=!n;
  if (!n) rows.innerHTML='<p class="empty">Use + in the sound library to add a track.</p>';
  heldPeak=0;
  presetControls();
  sync();
  drawLibrary();
  drawTimeline();
  $('trackArea').scrollTop=scroll;
  if (resume && n) transport.play();
  updateTransport();
}

// Paint sample peaks once per layout change; the moving playhead is separate.
function drawTimeline() {
  // Leave room for the vertical scrollbar on long mixes.
  $('ruler').style.marginRight=($('trackArea').offsetWidth-$('trackArea').clientWidth)+'px';
  const ruler=$('ruler'), width=ruler.clientWidth;
  if (!width) return;
  const step=[.5,1,2,4,5,10,20].find(t=>width*t/layout.length>=48) || 20;
  ruler.replaceChildren();
  for(let t=0;t<layout.length;t+=step) {
    const tick=document.createElement('span');
    tick.className='tick';
    tick.style.left=`${100*t/layout.length}%`;
    tick.textContent=`${t}s`;
    ruler.append(tick);
  }
  for(const [id,{buffer,clips}] of transport.tracks) {
    if ($('row-'+id).hidden) continue;
    const canvas=$('row-'+id).querySelector('canvas'), ctx=canvas.getContext('2d');
    const scale=Math.min(2,devicePixelRatio || 1), w=canvas.clientWidth, h=canvas.clientHeight;
    canvas.width=w*scale; canvas.height=h*scale;
    ctx.scale(scale,scale);
    for(let i=0;i*step/4<layout.length;++i) {
      ctx.fillStyle=i%4===0?'#333740':'#20242a';
      ctx.fillRect(Math.floor(w*i*step/4/layout.length),0,1,h);
    }
    const color=colors[id];
    const pcm=buffer.getChannelData(0);
    const bins=Math.max(1,Math.ceil(w*scale)), peaks=new Float32Array(bins), power=new Float32Array(bins);
    let max=.000001;
    for(const clip of clips) for(let i=clip.start;i<clip.start+clip.count;++i){
      const x=Math.floor(i*bins/pcm.length), value=Math.abs(pcm[i]);
      if(value>peaks[x]) peaks[x]=value;
      power[x]+=value*value;
      if(value>max) max=value;
    }
    for(const {start,count} of clips) {
      const x=w*start/buffer.length, size=Math.max(3,w*count/buffer.length);
      ctx.fillStyle=color+'24'; ctx.strokeStyle=color+'96';
      ctx.beginPath(); ctx.roundRect(x+.5,9.5,size-1,h-19,Math.min(4,size/3)); ctx.fill(); ctx.stroke();
      ctx.fillStyle=color;
      ctx.fillRect(x,10,2,h-20);
      ctx.fillRect(x,h/2,size,1);
    }
    for(let x=0;x<bins;++x) {
      if (!peaks[x]) continue;
      const height=(h-26)*peaks[x]/max;
      const body=Math.min(height,(h-26)*Math.sqrt(power[x]*bins/pcm.length)/max);
      ctx.fillStyle=color+'87';
      ctx.fillRect(x/scale,(h-height)/2,1/scale,height);
      ctx.fillStyle=color;
      ctx.fillRect(x/scale,(h-body)/2,1/scale,body);
    }
  }
  $('cursor').style.height=$('rows').offsetHeight+'px';
}
function locate(e,lane) {
  const box=lane.getBoundingClientRect();
  return clamp((e.clientX-box.left)/box.width*layout.length,0,layout.length);
}
function clipAt(id,time) {
  return transport.tracks.get(id).clips.findIndex(c=>c.start<=time*RATE && (c.start+c.count)>=time*RATE);
}
function beginDrag(e,lane,id) {
  if(e.button!==0)return;
  const start=locate(e,lane), index=clipAt(id,start);
  const clip=transport.tracks.get(id).clips[index];
  const movable=clip && clip.count < layout.length*RATE;
  const origin=movable ? layout.tracks[id][index].start : 0;
  const delta=ev=>clamp(origin+locate(ev,lane)-start,0,layout.length-clip.count/RATE);
  lane.setPointerCapture(e.pointerId);
  lane.onpointermove=ev=>{
    if (!movable || Math.abs(ev.clientX-e.clientX)<4) return;
    lane.style.boxShadow=`inset 0 -2px ${colors[id]}`;
    $('hint').textContent=`Move ${labels[id]} to ${delta(ev).toFixed(2)} s`;
    playhead(delta(ev));
  };
  const finish=ev=>{
    lane.onpointermove=lane.onpointerup=lane.onpointercancel=null;
    lane.style.boxShadow='';
    $('hint').textContent=defaultHint;
    if(ev.type==='pointercancel'){playhead(transport.time());return;}
    if(movable && Math.abs(ev.clientX-e.clientX)>=4) {
      remember(); layout.tracks[id][index].start=delta(ev);
      refreshScene(true);
    } else { transport.seek(start); updateTransport(); }
  };
  lane.onpointerup=lane.onpointercancel=finish;
}
function playhead(time) {
  $('cursor').style.transform=`translateX(${Math.min($('ruler').clientWidth-1,time/layout.length*$('ruler').clientWidth)}px)`;
  $('elapsed').textContent=clock(time);
  $('ruler').setAttribute('aria-valuenow',time.toFixed(2));
}
function updateTransport() {
  $('playBtn').innerHTML=icon(transport.playing?'pause':'play');
  $('playBtn').setAttribute('aria-label',transport.playing?'Pause':'Play');
  $('repeatBtn').setAttribute('aria-pressed',transport.repeat);
  for (const btn of document.querySelectorAll('[data-preview]')) {
    const active=transport.preview===btn.dataset.preview;
    btn.classList.toggle('previewing',active);
    btn.querySelector('use').setAttribute('href',active?'#stop':'#play');
  }
  if (!transport.playing) {
    for (const track of transport.tracks.values()) track.meter.style.transform='scaleX(0)';
  }
  playhead(transport.time());
}
const bars=[...document.querySelectorAll('.bar i')];
const levels=[0,0];
let lastMeterUpdate=0;
function animate() {
  if (transport.playing) {
    const now=transport.time();
    if (now>=layout.length) { transport.stop(); updateTransport(); }
    else {
      playhead(now);
      if (performance.now()-lastMeterUpdate>=32) {
        lastMeterUpdate=performance.now();
        for (const [id,track] of transport.tracks) {
          const peak=track.peaks[Math.floor(now*20)] * channelGain(id);
          const fraction=clamp(1+20*Math.log10(peak)/72,0,1);
          track.meter.style.transform=`scaleX(${fraction})`;
        }
      }
    }
  }
  if (transport.meters) {
    for (const [ch,{analyser,samples}] of transport.meters.entries()) {
      if (!transport.voices.size && !levels[ch]) continue;
      analyser.getFloatTimeDomainData(samples);
      let peak=0;
      for(let i=0;i<samples.length;i++) peak=Math.max(peak,Math.abs(samples[i]));
      heldPeak=Math.max(heldPeak,peak);
      levels[ch]=Math.max(levels[ch]-2,clamp((48+20*Math.log10(peak))*100/48,0,100));
      bars[ch].style.marginLeft=levels[ch]+'%';
    }
    const text=heldPeak ? signed(20*Math.log10(heldPeak))+' dB' : '−∞ dB';
    if ($('peak').textContent!==text) $('peak').textContent=text;
    $('peak').classList.toggle('hot',heldPeak>=1);
  }
  requestAnimationFrame(animate);
}
function modal(title,html) {
  $('dialogTitle').textContent=title;
  $('dialogBody').innerHTML=html;
  $('dialog').showModal();
}
function download(blob,extension) {
  const link=document.createElement('a');
  link.href=URL.createObjectURL(blob);
  link.download=`AH-6L-${sceneKey()}-mix.${extension}`;
  document.body.append(link);
  link.click();
  link.remove();
  setTimeout(()=>URL.revokeObjectURL(link.href),30000);
}
function exportMix() {
  modal('Export mix',`<p>Keep the settings for further tuning, or render the current scene for listening.</p>
    <button class="choice" id="jsonBtn">${icon('mix')}<span>Mix settings · JSON<small>All gains, scene edits, and mute and solo selections</small></span></button>
    <button class="choice" id="wavBtn">${icon('wave')}<span>Audio preview · WAV<small>${original?'Original':'My mix'} · ${layout.length} s · 48 kHz stereo · ${signed(state.master)} dB master</small></span></button>
    <p>Only the per-sound trims change the suggested SDEF gains. The master, scene levels, mute and solo affect listening only.</p>`);
  $('jsonBtn').onclick=()=>{
    download(new Blob([JSON.stringify(mixFile(),null,2)],{type:'application/json'}),'json');
    $('dialog').close();
  };
  $('wavBtn').onclick=()=>{
    $('dialog').close();
    try { download(transport.bounce(),'wav'); } catch(err) { notify(err.message); }
  };
}
function review() {
  const changes=Object.entries(state.db);
  modal('Gain changes',`<p>${changes.length?'Original → suggested linear SDEF gain across all scenes.':'Adjust a track fader to change its gain in every scene.'}</p>` +
    changes.map(([id,v])=>`<div class="change"><span title="AH6L_${id}.sdef">${labels[id]}<br>${signed(v)} dB</span>
    <code>${bank.channels[id].gain} → ${factor(bank.channels[id].gain*linear(v))}</code>
    <button data-reset="${id}" aria-label="Reset ${labels[id]}">${icon('reset')}</button></div>`).join(''));
  for (const b of $('dialogBody').querySelectorAll('[data-reset]')) b.onclick=()=>{
    remember();adjust(b.dataset.reset,0);review();
  };
}
function guide() {
  modal('Guide & shortcuts',`<p><b>Listen.</b> Pick a scene using its title. Space plays or pauses, Esc stops, L toggles looping. Click the ruler to seek. The small play buttons audition a sample alone at its current trim, bypassing scene levels, mute and solo.</p>
    <p><b>Flight presets.</b> Compare doors off and on, or listen from 25 m in front, beside or behind the aircraft. Solo Aft exhaust to check its direction. Use −/+ to move all present tracks in a group by 1 dB. Click the group name to show only those faders while hearing the full mix. Click again to show all.</p>
    <p><b>Tune.</b> Drag a gain fader or type a dB change. Double-click to reset. The × value is the suggested linear gain. The thin bars under faders show track peaks on the same scale before the master. Use M for mute, S for solo, A for original gains and B for your mix.</p>
    <p><b>Compose.</b> Use + to add a layer. Loops start at zero; clicks start at the playhead. Drag clips to move, double-click a lane to add another hit and right-click a clip to remove it. Ctrl+Z undoes, Ctrl+Y redoes.</p>
    <p><b>Keep your work.</b> Trims follow a sound across scenes. Each grip speed has a separate arrangement. Export JSON to back up or share settings. This local preview never writes DCS files.</p>
    <p><b>Preview conditions.</b> The aircraft sound scripts drive representative flight states. The 42 s startup uses battery power and the normal pump-off sequence. Door filtering and listener position are estimates. No DCS spatial processing or live telemetry. Waveforms are scaled separately per track.</p>`);
}
const defaultHint=$('hint').textContent;
function chooseScene(id) {
  if (id===state.scene) return;
  const samePhase=bank.presets[id] && bank.presets[id].phase===bank.presets[state.scene]?.phase;
  remember();
  state.scene=id;
  refreshScene(Boolean(samePhase));
}
function options(title,ids) {
  return `<optgroup label="${title}">${ids.map(id=>`<option value="${id}">${scenes[id]}</option>`).join('')}</optgroup>`;
}
for (const [view,name] of Object.entries(views)) {
  $('scene').insertAdjacentHTML('beforeend',options(name,Object.keys(phases).map(phase=>view+'_'+phase)));
  const button=document.createElement('button');
  button.textContent=name;
  button.value=view;
  button.onclick=()=>chooseScene(view+'_'+bank.presets[state.scene].phase);
  $('views').append(button);
}
$('scene').insertAdjacentHTML('beforeend',options('Individual checks & custom mix',Object.keys(checks)));
$('scene').onchange=e=>chooseScene(e.target.value);
$('trackCount').onclick=()=>filterRows(null);
for(const speed of speeds) {
  const button=document.createElement('button');
  button.textContent=speed+'%';button.value=speed;
  button.onclick=()=>{
    if(state.speed!==speed) {
      const resume=transport.playing;
      remember();state.speed=speed;refreshScene();
      if (resume) {transport.play();updateTransport();}
    }
  };
  $('speed').append(button);
}
$('playBtn').onclick=()=>{ if(transport.playing) transport.stop(); else transport.play(); updateTransport(); };
$('stopBtn').onclick=()=>{ transport.stop(); transport.position=0; updateTransport(); };
$('repeatBtn').onclick=()=>{ transport.repeat=!transport.repeat; if(transport.playing) transport.play(); updateTransport(); };
$('original').onclick=()=>{original=true;sync();};
$('edited').onclick=()=>{original=false;sync();};
$('undoBtn').onclick=()=>restore(undo,redo);
$('redoBtn').onclick=()=>restore(redo,undo);
$('peak').onclick=()=>{heldPeak=0;};
bindSlider($('volume'),-6,v=>{state.master=v;sync();});
$('ruler').onclick=e=>{transport.seek(locate(e,$('ruler')));updateTransport();};
$('ruler').onkeydown=e=>{
  if (!['ArrowLeft','ArrowRight'].includes(e.key)) return;
  e.preventDefault();
  transport.seek(transport.time() + (e.key==='ArrowLeft'?-.1:.1));updateTransport();
};
$('search').oninput=drawLibrary;
$('openLibrary').onclick=()=>document.body.classList.add('showLibrary');
$('shade').onclick=$('hideLibrary').onclick=()=>document.body.classList.remove('showLibrary');
$('dismiss').onclick=()=>$('dialog').close();
$('helpBtn').onclick=guide;
$('changes').onclick=review;
$('exportBtn').onclick=exportMix;
$('importBtn').onclick=()=>$('file').click();
$('file').onchange=async e=>{
  const file=e.target.files[0];
  if(!file) return;
  e.target.value='';
  try {
    if(file.size>1000000) throw new Error('Mix files must be smaller than 1 MB.');
    const loaded=checked(JSON.parse(await file.text()));
    remember(); state=loaded; original=false; refreshScene();
    notify('Mix imported. Undo to restore the previous settings.');
  } catch(err) {notify(err.message);}
};
$('resetBtn').onclick=()=>{
  modal('Reset mix',`<button id="resetScene" class="choice">${icon('layers')}<span>Reset scene<small>Restore the current tracks, timing and monitoring. Keep all gains.</small></span></button>
    <button id="resetGains" class="choice">${icon('mix')}<span>Reset all gains<small>Restore the original gains across all scenes. Keep arrangements.</small></span></button>`);
  $('resetScene').onclick=()=>{remember();delete state.layouts[sceneKey()];refreshScene();$('dialog').close();};
  $('resetGains').onclick=()=>{remember();state.db={};original=false;sync();$('dialog').close();};
};
document.addEventListener('click',e=>{
  const button=e.target.closest('[data-preview]');
  if(button) {transport.audition(button.dataset.preview);updateTransport();}
});
document.addEventListener('keydown',e=>{
  if($('dialog').open || e.target.matches('select,input:not([type=range])') || e.altKey) return;
  const key=e.key.toLowerCase();
  if(e.ctrlKey||e.metaKey) {
    if(key==='z'||key==='y'){ e.preventDefault(); $(key==='y'||e.shiftKey?'redoBtn':'undoBtn').click(); }
    return;
  }
  const action={' ':'playBtn',escape:'stopBtn',l:'repeatBtn',a:'original',b:'edited'}[key];
  if(action && !e.repeat){e.preventDefault();$(action).click();}
});
try {
  const old=localStorage.getItem(storageKey);
  if(old) state=checked(JSON.parse(old));
} catch {notify('Could not restore local settings. Use Import to load a saved mix.');}
refreshScene();
new ResizeObserver(drawTimeline).observe($('rows'));
requestAnimationFrame(animate);
