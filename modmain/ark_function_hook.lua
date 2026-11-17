-- 全局函数 Hook 工具，供其他模组调用。
-- 对同一 (obj, funcName) 只安装一次调度器，所有中间件共享同一条链，
-- 避免多次包装导致的调用栈嵌套。
--
-- 包装器会直接保留一条到 original 的函数 upvalue 链，
-- 兼容 soraupvaluehelper 这类仅递归 function upvalue 的查找工具。
--
-- 注册表不持有 obj 或 Hook 链；链由目标上的调度器保活。
-- Lua 5.1 中 middleware 可能闭包引用 obj，因此 key 和 value 都必须为弱引用。
--
-- 用法：
--   ArkHooks.HookFunction(obj, funcName, fn)
--   ArkHooks.UnhookFunction(obj, funcName, fn)
--
-- fn 签名：function(next, ...) ... return next(...) end

-- ── 注册表 ────────────────────────────────────────────────────────────────────
-- _registry[obj] = { [funcName] = entry }
-- entry = { original = fn, mws = [ fn, ... ] }
local _registry = setmetatable({}, { __mode = "kv" })

local function _noop(...)
end

-- ── 核心逻辑 ──────────────────────────────────────────────────────────────────

local function _getOrCreateEntry(obj, funcName)
  local objHooks = _registry[obj]
  if not objHooks then
    objHooks = {}
    _registry[obj] = objHooks
  end

  local entry = objHooks[funcName]
  if not entry then
    local original = obj[funcName]
    assert(original == nil or type(original) == "function",
      "ArkHooks.HookFunction: '" .. tostring(funcName) .. "' 必须是函数或 nil: " .. tostring(obj))
    local mws = {}
    local original_ref = original or _noop
    local dispatch

    dispatch = function(i, ...)
      if mws[i] then
        return mws[i](function(...) return dispatch(i + 1, ...) end, ...)
      else
        return original_ref(...)
      end
    end

    entry = {
      original = original,
      mws      = mws,
    }
    -- 安装调度器；链空时透传，不还原原函数（保持与其他模组 hook 的兼容性）
    -- dispatch(i) 每层使用独立的 i 值，支持同一函数的递归/重入调用。
    obj[funcName] = function(...)
      -- 调度器持有整张对象索引，确保 GC 后仍能继续注册和移除 Hook。
      local hooks = objHooks
      local _ = original_ref
      return dispatch(1, ...)
    end
    objHooks[funcName] = entry
  end

  return entry
end

-- ── 公开 API ──────────────────────────────────────────────────────────────────

--- 向 obj[funcName] 中间件链末尾追加 fn。允许多次注册同一 fn，每次注册对应一次独立调用。
--- @param obj      table|userdata  目标对象
--- @param funcName string          被 hook 的方法名
--- @param fn       function        中间件，签名 function(next, ...) end
local function HookFunction(obj, funcName, fn)
  local t = type(obj)
  assert(t == "table" or t == "userdata",
    "ArkHooks.HookFunction: obj 必须是 table 或 userdata，得到 " .. t)
  assert(type(funcName) == "string",
    "ArkHooks.HookFunction: funcName 必须是字符串")
  assert(type(fn) == "function",
    "ArkHooks.HookFunction: fn 必须是函数")

  local entry = _getOrCreateEntry(obj, funcName)
  table.insert(entry.mws, fn)
end

--- 移除 obj[funcName] 中间件链中的 fn（幂等，不存在时静默返回）。
--- @param obj      table|userdata  目标对象
--- @param funcName string          被 hook 的方法名
--- @param fn       function        传入 HookFunction 的同一函数引用
local function UnhookFunction(obj, funcName, fn)
  if obj == nil or fn == nil then return end
  local objHooks = _registry[obj]
  if not objHooks then return end
  local entry = objHooks[funcName]
  if not entry then return end
  local mws = entry.mws
  for i, mw in ipairs(mws) do
    if mw == fn then
      table.remove(mws, i)
      return
    end
  end
end

-- ── 导出 ──────────────────────────────────────────────────────────────────────

GLOBAL.ArkHookFunction   = HookFunction
GLOBAL.ArkUnhookFunction = UnhookFunction
