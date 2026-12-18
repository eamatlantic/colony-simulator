-- Minimal Roblox-style require shim: script / script.Parent / child lookup over the file system.
local cache = {}
local proxies = {}
local function exists(p) return (pcall(readfile, p)) end
local makeProxy
local function dirname(p) return (string.match(p, "^(.*)/[^/]+$")) end
makeProxy = function(path, isDir)
  local key = path .. (isDir and "/" or "")
  if proxies[key] then return proxies[key] end
  local px = setmetatable({ __path = path, __isDir = isDir }, { __index = function(t, name)
    if name == "Parent" then
      local base = isDir and path or path
      return makeProxy(dirname(base), true)
    end
    if not isDir then error("file module has no child " .. name) end
    if exists(path .. "/" .. name .. ".luau") then return makeProxy(path .. "/" .. name .. ".luau", false) end
    return makeProxy(path .. "/" .. name, true)
  end })
  proxies[key] = px
  return px
end
-- WaitForChild support
local function req(px)
  local file = px.__isDir and (px.__path .. "/init.luau") or px.__path
  if cache[file] ~= nil then return cache[file] end
  local src = readfile(file)
  local fn, err = loadstring(src, "@" .. file)
  if not fn then error(err) end
  local env = setmetatable({ script = px, require = req }, { __index = _G })
  setfenv(fn, env)
  local v = fn()
  cache[file] = v
  return v
end
return function(path)
  if exists(path) then return req(makeProxy(path, false)) end
  return req(makeProxy(path, true))
end
