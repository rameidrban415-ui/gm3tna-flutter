'use strict';
const fs = require('node:fs');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const src = fs.readFileSync(process.argv[2], 'utf8');
function extract(a, b) {
  const x = src.indexOf(a), y = src.indexOf(b, x+1);
  assert(x >= 0 && y > x, a);
  return src.slice(x, y);
}
let allowed = true, saved = 0, broadcasts = 0, replies = [];
const room = {
  id: 'test', members: new Map([['id', { deviceId: 'device', name: 'owner' }]]),
  micSeconds: 120, cameraAllowed: true, welcome: '',
  addLog(){}, systemLine(){}, broadcastRoster(){}, broadcast(){},
};
const ctx = vm.createContext({
  room, id: 'id', RANK: { support: 7, master: 5 },
  hasRoomPermission: () => allowed, canEditRoomSettings: () => allowed,
  rankOf: () => 5, isSupportDevice: () => false,
  mayChangeMasterPermissions: () => true, accountForDevice: () => ({}),
  rawSend: (type, value) => replies.push({type, value}),
  saveState: () => saved++, enforceTalkPolicy(){},
  roomAccountCounts: () => ({}),
  console,
});
vm.runInContext(extract('const ROOM_SETTING_ENUMS =','function broadcastRoomSettings(room)') +
  '\nthis.normalize = normalizeRoomSettings; this.payload = roomSettingsPayload; this.broadcastRoomSettings = () => {};',ctx);
// Count real handler saves and broadcasts; no socket or running service.
ctx.broadcastRoomSettings = () => broadcasts++;
const start = src.indexOf("    if (msg.type === 'room.settings.update') {");
const end = src.indexOf("\n    }",src.indexOf("      if (welcomeChanged) {",start)) + 6;
assert(start >= 0 && end > start);
vm.runInContext('this.update = function(msg) { '+src.slice(start,end)+' };',ctx);
const snapshot = () => JSON.parse(JSON.stringify(room.settings));
const set = settings => ctx.update({type:'room.settings.update',settings});
room.settings = ctx.normalize({roomColors:{bar:0xFFBA1122,chat:0xFFFFFFFF}});
assert.equal(room.settings.windowsRoomColors.frame,0xFF143E45);
const legacy = snapshot().roomColors;
set({windowsRoomColors:{frame:0xFF223344,chatText:0xFF010203}});
assert.deepEqual(snapshot().roomColors,legacy);
assert.equal(room.settings.windowsRoomColors.frame,0xFF223344);
assert.equal(room.settings.windowsRoomColors.bar,0xFF27565B);
const windows = snapshot().windowsRoomColors;
set({roomColors:{bar:0xFF113355}});
assert.deepEqual(snapshot().windowsRoomColors,windows);
set({windowsRoomColors:{composer:0xFFAABBCC}});
assert.equal(room.settings.windowsRoomColors.frame,0xFF223344);
assert.equal(room.settings.windowsRoomColors.composer,0xFFAABBCC);
const persisted = snapshot();
room.settings = ctx.normalize(JSON.parse(JSON.stringify(persisted)));
assert.deepEqual(snapshot(),persisted);
assert.deepEqual(JSON.parse(JSON.stringify(ctx.payload(room).settings.windowsRoomColors)),persisted.windowsRoomColors);
for (const invalid of [null,[], {frame:0x44123456}, {frame:0xFF123456+.5}, {frame:'4278190080'}, {foo:0xFF123456}, JSON.parse('{"__proto__":4278190080}')]) {
  const count=saved;
  set({windowsRoomColors: invalid});
  assert.equal(replies.at(-1).type,'error');
  assert.equal(saved,count);
  assert.deepEqual(snapshot(),persisted);
}
allowed=false;
set({windowsRoomColors:{bar:0xFF000000}});
assert.equal(replies.at(-1).type,'denied');
assert.deepEqual(snapshot(),persisted);
assert.equal(saved,3);
assert.equal(broadcasts,3);
console.log('PASS: legacy migration, independent Windows/Android updates, partial merge, payload, persistence, invalid input and permission denial');
