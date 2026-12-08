// Runs a Lua test file on fengari (Lua 5.3 in JavaScript) so the addon tests
// need no Lua install. Usage: node tests/run.js tests/smoke.lua
// The tests exit with status 1 when any check fails.
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require("fengari");

const file = process.argv[2] || "tests/smoke.lua";
const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
if (lauxlib.luaL_dofile(L, to_luastring(file)) !== lua.LUA_OK) {
  console.error(to_jsstring(lua.lua_tostring(L, -1)));
  process.exit(1);
}
