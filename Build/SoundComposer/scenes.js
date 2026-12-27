// Listening arrangements. Levels here are preview cues, separate from SDEF gains.
const library = [
  ['Throttle', 'grip', {
    GripOpen: 'Grip open', GripClose: 'Grip close', GripStop: 'End stop',
    CutoffOpen: 'Collar release', CutoffLock: 'Collar lock',
  }],
  ['Switches', 'switch', {
    Contactor: 'Battery contactor', Toggle: 'Toggle up', ToggleDown: 'Toggle down',
    CautionTest: 'Caution test', ReignTest: 'Re-ignition test',
    ReignTicks: 'Ignition ticks', ReignReturn: 'Spring return',
  }],
  ['Electrical', 'bolt', {Inverter: 'Inverter', Pump: 'Fuel pump', EngineWarning: 'Warning horn'}],
  ['Radios', 'layers', {ADFStatic: 'ADF static'}],
  ['Startup', 'power', {
    StarterRelay: 'Starter relay', StarterMotor: 'Starter motor', Igniter: 'Igniter',
    CoreSweep: 'Core sweep', LightOff: 'Light-off',
  }],
  ['Engine', 'engine', {
    CoreWhine: 'Core whine', CoreWhineScatter: 'Core reflection',
    Burn: 'Combustion', BurnScatter: 'Burn reflection',
    GasFlow: 'Gas flow', GasFlowScatter: 'Flow reflection',
    Exhaust: 'Aft exhaust',
    Turbine: 'Turbine', TurbineScatter: 'Turbine reflection',
    GearMesh: 'Gear mesh', DriveWhine: 'Drive whine', Accessory: 'Accessory train',
  }],
  ['Distant engine', 'engine', {
    FarStarterMotor: 'Distant starter', FarCoreSweep: 'Distant sweep', FarLightOff: 'Distant light-off',
    FarCoreWhine: 'Distant core', FarBurn: 'Distant combustion', FarGasFlow: 'Distant flow',
    FarTurbine: 'Distant turbine',
  }],
  ['Exterior rotor', 'rotor', {
    RotorThumpInt: 'Hub thump', ForwardDisc: 'Forward disc', RotorSlapInt: 'Blade slap',
    BladeWashInt: 'Rotor wash', RotorWhistleInt: 'Rotor whistle', TailRotor: 'Tail rotor',
  }],
  ['Distant rotor', 'rotor', {
    FarRotorThumpInt: 'Distant thump', FarRotorSlapInt: 'Distant slap',
    FarBladeWashInt: 'Distant wash', FarRotorWhistleInt: 'Distant whistle',
    FarTailRotor: 'Distant tail', FarBuffetHub: 'Distant hub buffet', FarBuffetSlap: 'Distant slap buffet',
  }],
  ['Cabin rotor', 'cabin', {
    RotorFrame: 'Frame vibration', OpenRumble: 'Cabin rumble', OpenDisc: 'Cabin disc',
    OpenThump: 'Cabin thump', OpenSlap: 'Cabin slap', OpenWash: 'Cabin wash', OpenTail: 'Cabin tail',
  }],
  ['Buffet', 'pulse', {
    BuffetHub: 'Hub buffet', BuffetSlap: 'Slap buffet', CabinBuffetDisc: 'Disc buffet',
    CabinBuffetRumble: 'Rumble buffet', CabinBuffetSlap: 'Cabin slap buffet',
    CabinBuffetThump: 'Cabin thump buffet',
  }],
];
const labels = Object.assign({}, ...library.map(group => group[2]));
const shots = new Set(['GripStop','CutoffOpen','CutoffLock','Contactor','Toggle','ToggleDown',
  'CautionTest','ReignTest','ReignReturn','StarterRelay','Igniter','LightOff','FarLightOff']);
const speeds = [25, 50, 75, 100];
const phases = {startup:'Startup', idle:'Idle', hover:'Hover', cruise:'Cruise', loaded:'Loaded turn'};
const views = {open:'Doors off', closed:'Doors on', front:'Front', outside:'Side', rear:'Rear'};
const checks = {
  throttle: 'Throttle cycle', running: 'Throttle · idle background',
  switches: 'Switch check', power: 'Electrical check', df: 'ADF · open then squelched',
  start: 'Short engine start', idle: 'Idle engine only', hover: 'Cabin rotor check', rotor: 'Exterior rotor',
  buffet: 'Buffet layers', custom: 'Custom mix',
};
const scenes = {...checks};
for (const [key, {view, phase}] of Object.entries(bank.presets)) {
  const location = view==='open' || view==='closed' ? 'In-cabin' : 'Exterior · 25 m';
  scenes[key] = `${location} · ${phases[phase]}`;
}
// A linked adjustment writes the individual trims of the present layers.
// Each definition belongs to one group. There is no hidden second gain.
const linked = {
  'Main rotor': ['RotorThumpInt','ForwardDisc','RotorSlapInt','BladeWashInt','RotorWhistleInt',
    'RotorFrame','OpenRumble','OpenDisc','OpenThump','OpenSlap','OpenWash','BuffetHub',
    'BuffetSlap','CabinBuffetDisc','CabinBuffetRumble','CabinBuffetSlap','CabinBuffetThump',
    'FarRotorThumpInt','FarRotorSlapInt','FarBladeWashInt','FarRotorWhistleInt','FarBuffetHub','FarBuffetSlap'],
  'Tail rotor': ['TailRotor','OpenTail','FarTailRotor'],
  'Turbine': ['Turbine','TurbineScatter','FarTurbine'],
  'Core & flow': ['CoreWhine','CoreWhineScatter','Burn','BurnScatter','GasFlow','GasFlowScatter','Exhaust',
    'FarCoreWhine','FarBurn','FarGasFlow'],
};
const priority = ['Turbine','RotorThumpInt','TailRotor','CoreWhine','RotorFrame','RotorSlapInt'];
const hasGripSpeed = id => id === 'throttle' || id === 'running';
const cue = (start, duration = 0, level = 1, pitch = 1, endPitch = pitch) =>
  ({start, duration, level, pitch, endPitch});
const hits = (...times) => times.map(t => cue(t));
const loop = (level, pitch = 1) => [cue(0, 0, level, pitch)];

function arrangement(id, speed) {
  const preset = bank.presets[id];
  if (preset) {
    const tracks = structuredClone(preset.tracks);
    // Start with the principal sources side by side; order startup by onset.
    const order = preset.phase==='startup' ? [] : priority;
    const names = [...new Set([...order, ...Object.keys(tracks)])].filter(name => tracks[name]);
    return {length:preset.length, tracks:Object.fromEntries(names.map(name => [name,tracks[name]]))};
  }
  let length = 8;
  let tracks;
  switch (id) {
    case 'running':
    case 'throttle': {
      // 60 degrees to idle, then 100 to full. On return, release the
      // collar at idle before continuing to cutoff. Only the grip moves faster.
      const rate = speed / 100;
      const turn = (start, duration) => cue(start, duration, rate ** .55, .88 + .12 * Math.sqrt(rate));
      const lock = .25 + 60 / (200 * rate);
      const full = lock + .5 + 100 / (200 * rate);
      const idle = full + .6 + 100 / (225 * rate);
      const cutoff = idle + .8 + 60 / (225 * rate);
      length = Math.ceil(cutoff + .6);
      tracks = {
        GripOpen: [turn(.25, lock - .25), turn(lock + .5, full - lock - .5)],
        GripClose: [turn(full + .6, idle - full - .6), turn(idle + .8, cutoff - idle - .8)],
        GripStop: hits(full, cutoff), CutoffOpen: hits(idle + .4), CutoffLock: hits(lock),
      };
      // Keep the engine steady to hear masking throughout the same cycle.
      if (id === 'running') Object.assign(tracks, arrangement('idle').tracks, {
        Inverter: loop(.19), Pump: loop(.32),
      });
      break;
    }
    case 'switches':
      length = 6;
      tracks = {
        Contactor: hits(.3, 5.6), Toggle: hits(.85, 1.35), ToggleDown: hits(4.65, 5.15),
        CautionTest: hits(1.95), ReignTest: hits(2.6), ReignTicks: [cue(2.63, 1.39)],
        ReignReturn: hits(4.03),
      };
      break;
    case 'df':
      tracks = {ADFStatic: [cue(0, 4, .72), cue(4, 4, .12)]};
      break;
    case 'power':
      tracks = {
        Contactor: hits(.2, 7.55), Inverter: [cue(.24, 7.3, .19)], Toggle: hits(1.1),
        Pump: [cue(1.14, 4.85, .32)], ToggleDown: hits(6), EngineWarning: [cue(3, 1.5, .25)],
      };
      break;
    case 'start': {
      length = 12;
      const lightOff = 3.63;
      tracks = {
        Contactor: hits(.2), Inverter: [cue(.25, 11.75, .19)],
        StarterRelay: [cue(1, 0, 1.97), cue(8, 0, 1.18, .78)],
        StarterMotor: [cue(1, 7, .95, .28, 1.93)],
        Igniter: bank.presets.open_startup.tracks.Igniter
          .map(hit => cue(hit.start - 1, 0, hit.level)).filter(hit => hit.start < lightOff),
        CoreSweep: [cue(1.25, 2.4, .8, .08, .62)],
        CoreWhine: [cue(1.3, 7.5, .76, .08, 1.52), cue(8.8, 3.2, .9, 1.52)],
        GripOpen: [cue(3, .6, .68, .96)], CutoffLock: hits(3.6),
        LightOff: [cue(lightOff, 0, .82)], Burn: [cue(3.7, 8.3, .66, .88, 1.18)],
        GasFlow: [cue(4.1, 7.9, .45, .65, 1)], Turbine: [cue(5, 7, .25, .37, .77)],
      };
      break;
    }
    case 'idle':
      tracks = {
        CoreWhine: loop(.64, 1.52), CoreWhineScatter: loop(.26, 1.52),
        Burn: loop(.61, 1.18), BurnScatter: loop(.25, 1.18),
        GasFlow: loop(.38, 1), GasFlowScatter: loop(.15, 1),
        Turbine: loop(.24, .77), TurbineScatter: loop(.10, .77),
        Accessory: loop(.22), GearMesh: loop(.2, .65), DriveWhine: loop(.29, .65),
      };
      break;
    case 'hover':
      tracks = {
        RotorFrame: loop(.32), OpenRumble: loop(.31), OpenDisc: loop(.31),
        OpenThump: loop(.12), OpenSlap: loop(.12), OpenWash: loop(.09), OpenTail: loop(.42),
        Turbine: loop(.19), CoreWhine: loop(.51, 1.72), GasFlow: loop(.29, 1.2),
      };
      break;
    case 'rotor':
      tracks = {
        RotorThumpInt: loop(.45), ForwardDisc: loop(.41), RotorSlapInt: loop(.37),
        BladeWashInt: loop(.69), RotorWhistleInt: loop(.33, 1.15), TailRotor: loop(.37),
      };
      break;
    case 'buffet':
      tracks = {
        BuffetHub: loop(.34), BuffetSlap: loop(.34), CabinBuffetDisc: loop(.21),
        CabinBuffetRumble: loop(.21), CabinBuffetSlap: loop(.21), CabinBuffetThump: loop(.21),
      };
      break;
    case 'custom':
      tracks = {};
      break;
  }
  return {length, tracks};
}
