// Keep rendering independent of the output device. The timeline, real-time
// playback and WAV bounce all use the same untrimmed 48 kHz channel buffers.
const RATE = 48000;
const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
const linear = db => 10 ** (db / 20);
const sampleCache = new Map();
const bands = {
  bass: {type:'lowshelf', frequency:140, label:'Bass'},
  treble: {type:'highshelf', frequency:5000, label:'Treble'},
};

// Use the same shelves for audition, live playback and the offline stereo mix.
function connectChannel(ctx, source, output, id, level) {
  const gain = ctx.createGain(), filters = {};
  gain.gain.value = level;
  let tail = source;
  for (const [key, band] of Object.entries(bands)) {
    const filter = ctx.createBiquadFilter();
    filter.type = band.type;
    filter.frequency.value = band.frequency;
    filter.gain.value = tone(id,key);
    filters[key] = filter;
    tail.connect(filter);
    tail = filter;
  }
  tail.connect(gain).connect(output);
  return {source,gain,filters};
}

function sampleFor(id) {
  const key = bank.channels[id].sample;
  if (!sampleCache.has(key)) {
    const sample = bank.samples[key];
    const bytes = atob(sample.pcm);
    const channels = Array.from({length: sample.channels}, () => new Float32Array(sample.frames));
    let index = 0;
    for (let i = 0; i < sample.frames; ++i) {
      for (let ch = 0; ch < channels.length; ++ch) {
        const word = bytes.charCodeAt(index++) | (bytes.charCodeAt(index++) << 8);
        channels[ch][i] = (word << 16 >> 16) / 32768;
      }
    }
    sampleCache.set(key, {channels, rate: sample.rate, frames: sample.frames});
  }
  return sampleCache.get(key);
}

function renderTrack(id, events, length, automation) {
  const sample = sampleFor(id);
  const buffer = new AudioBuffer({length: Math.round(length * RATE),
    numberOfChannels: sample.channels.length, sampleRate: RATE});
  const ratio = sample.rate * bank.channels[id].pitch / RATE;
  const clips = [];
  for (const event of events) {
    const start = Math.round(event.start * RATE);
    const count = Math.min(buffer.length - start, event.duration ? Math.round(event.duration * RATE)
      : shots.has(id) ? Math.ceil(sample.frames / (event.pitch * ratio)) : buffer.length);
    if (count <= 0) continue;
    clips.push({start, count});
    const curve = event.automated ? automation : null;
    const block = curve ? RATE/20 : count;
    // Approximate closed-door attenuation of world sources only. The cabin
    // reinforcement shares the sample and stays unfiltered.
    const alpha = 1 - Math.exp(-2*Math.PI*1200/RATE);
    for (let ch = 0; ch < sample.channels.length; ++ch) {
      const input = sample.channels[ch], output = buffer.getChannelData(ch);
      const once = shots.has(id);
      let at = 0, low = 0;
      // Interpolate each 50 ms controller interval without restarting the
      // sample, keeping the rotor layers and engine reflections in phase.
      for (let base = 0; base < count; base += block) {
        const index = base/block;
        const a = curve?.[index] ?? [event.level,event.filtered || 0,event.pitch];
        const b = curve ? curve[index+1] || a : [a[0],a[1],event.endPitch];
        const end = Math.min(count,base+block);
        for (let i = base; i < end; ++i) {
          const j = Math.floor(at);
          const v = input[j] + (input[(j+1) % input.length] - input[j]) * (at-j);
          const fade = once ? 1 : Math.min(1, i/240, (count-i-1)/720);
          const f = (i-base)/block;
          low += alpha*(v-low);
          output[start+i] += fade*(v*(a[0]+f*(b[0]-a[0])) + low*(a[1]+f*(b[1]-a[1])));
          at += ratio * (a[2]+f*(b[2]-a[2]));
          if (at >= input.length) {
            if (once) break;
            at -= input.length;
          }
        }
      }
    }
  }
  // Compare actual levels on a common scale, independent of the per-track
  // waveform zoom. Include both sides of stereo sources.
  const peaks=new Float32Array(Math.ceil(length*20));
  for (let ch=0; ch<buffer.numberOfChannels; ++ch) {
    const pcm=buffer.getChannelData(ch);
    for (const {start,count} of clips) {
      for (let i=start; i<start+count; ++i) {
        const bin=Math.floor(i/(RATE/20));
        peaks[bin]=Math.max(peaks[bin],Math.abs(pcm[i]));
      }
    }
  }
  return {buffer, clips, peaks};
}

class Transport {
  constructor() {
    this.tracks = new Map();
    this.voices = new Map();
    this.position = 0;
    this.playing = false;
    this.repeat = true;
    this.preview = null;
  }
  init() {
    if (!this.ctx) {
      this.ctx = new AudioContext({sampleRate: RATE});
      this.master = this.ctx.createGain();
      this.master.channelCount = 2;
      this.master.channelCountMode = 'explicit';
      this.master.connect(this.ctx.destination);
      const split = this.ctx.createChannelSplitter(2);
      this.master.connect(split);
      this.meters = [0,1].map(ch => {
        const analyser = this.ctx.createAnalyser();
        analyser.fftSize = 2048;
        split.connect(analyser, ch);
        return {analyser, samples: new Float32Array(analyser.fftSize)};
      });
      this.master.gain.value = linear(state.master);
    }
    if (this.ctx.state === 'suspended') this.ctx.resume().catch(err => notify(err.message));
  }
  time() {
    if (!this.playing) return this.position;
    const t = Math.max(0, this.ctx.currentTime - this.origin);
    return this.repeat ? t % this.length : Math.min(t, this.length);
  }
  voice(id, buffer, when, offset, level, repeat, rate = 1) {
    const source = this.ctx.createBufferSource();
    source.buffer = buffer;
    source.loop = repeat;
    source.playbackRate.value = rate;
    this.voices.set(id, connectChannel(this.ctx,source,this.master,id,level));
    source.start(when, offset);
    return source;
  }
  refresh() {
    if (!this.ctx) return;
    const now = this.ctx.currentTime;
    this.master.gain.setTargetAtTime(linear(state.master), now, .008);
    for (const [id, {gain,filters}] of this.voices) {
      gain.gain.setTargetAtTime(channelGain(id, Boolean(this.preview)), now, .006);
      for (const [key,filter] of Object.entries(filters)) {
        filter.gain.setTargetAtTime(tone(id,key), now, .008);
      }
    }
  }
  stop() {
    this.position = this.time();
    this.playing = false;
    this.preview = null;
    for (const {gain, source} of this.voices.values()) {
      const now = this.ctx.currentTime;
      gain.gain.cancelScheduledValues(now);
      gain.gain.setTargetAtTime(0, now, .003);
      source.onended = null;
      source.stop(now + .02);
    }
    this.voices.clear();
  }
  play() {
    this.init();
    this.stop();
    if (!this.tracks.size) return;
    if (this.position >= this.length) this.position = 0;
    const when = this.ctx.currentTime + .025;
    this.origin = when - this.position;
    for (const [id, {buffer}] of this.tracks) {
      this.voice(id, buffer, when, this.position, channelGain(id), this.repeat);
    }
    this.playing = true;
  }
  audition(id) {
    this.init();
    const prior = this.preview;
    this.stop();
    if (prior === id) return;
    this.preview = id;
    const {channels, rate, frames} = sampleFor(id);
    const buffer = new AudioBuffer({numberOfChannels: channels.length, length: frames, sampleRate: rate});
    channels.forEach((array, i) => buffer.copyToChannel(array, i));
    const source = this.voice(id, buffer, this.ctx.currentTime, 0, channelGain(id, true),
      !shots.has(id), bank.channels[id].pitch);
    source.onended = () => {
      if (source === this.voices.get(id)?.source) {
        this.preview = null;
        this.voices.clear();
        updateTransport();
      }
    };
  }
  seek(seconds) {
    const resume = this.playing;
    this.stop();
    this.position = clamp(seconds, 0, this.length);
    if (resume) this.play();
  }
  async bounce() {
    const frames = Math.round(this.length * RATE);
    const ctx = new OfflineAudioContext(2, frames, RATE);
    const master = ctx.createGain();
    master.gain.value = linear(state.master);
    master.connect(ctx.destination);
    for (const [id, {buffer}] of this.tracks) {
      const gain = channelGain(id);
      if (!gain) continue;
      const source = ctx.createBufferSource();
      source.buffer = buffer;
      connectChannel(ctx,source,master,id,gain);
      source.start();
    }
    const rendered = await ctx.startRendering();
    const mix = new Float32Array(frames * 2);
    for (let ch = 0; ch < 2; ch++) {
      const samples = rendered.getChannelData(ch);
      for (let i = 0; i < frames; ++i) mix[2*i+ch] = samples[i];
    }
    let peak = 0;
    for (const v of mix) peak = Math.max(peak, Math.abs(v));
    if (peak > 1) throw new Error(`Mix clips by ${(20*Math.log10(peak)).toFixed(1)} dB. Lower the master and retry.`);
    if (!peak) throw new Error('The mix is silent. Check the mute and solo buttons.');
    const bytes = new ArrayBuffer(44 + 4*frames), view = new DataView(bytes);
    const tag = (offset, text) => [...text].forEach((c,i) => view.setUint8(offset+i, c.charCodeAt(0)));
    tag(0,'RIFF'); view.setUint32(4, bytes.byteLength-8, true); tag(8,'WAVEfmt ');
    view.setUint32(16,16,true); view.setUint16(20,1,true); view.setUint16(22,2,true);
    view.setUint32(24,RATE,true); view.setUint32(28,RATE*4,true);
    view.setUint16(32,4,true); view.setUint16(34,16,true);
    tag(36,'data'); view.setUint32(40,frames*4,true);
    for (let i = 0; i < mix.length; ++i) view.setInt16(44+2*i, Math.round(mix[i]*32767), true);
    return new Blob([bytes], {type:'audio/wav'});
  }
}
