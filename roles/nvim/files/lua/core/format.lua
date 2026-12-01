-- Format-on-save control, replacing LazyVim's util.format.
--
-- Autoformat is OFF globally (`vim.g.autoformat = false` in core/options.lua).
-- `vim.b.autoformat` overrides it per buffer, so you can opt a single buffer in
-- or out. conform.nvim asks `M.enabled()` on every save.
local M = {}

---@param buf? integer
---@return boolean
function M.enabled(buf)
  buf = (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
  local gaf = vim.g.autoformat
  local baf = vim.b[buf].autoformat

  -- a buffer-local setting always wins
  if baf ~= nil then
    return baf
  end
  return gaf == nil or gaf
end

---@param opts? { buf?: integer, global?: boolean }
function M.toggle(opts)
  opts = opts or {}
  local buf = opts.buf or vim.api.nvim_get_current_buf()
  local enable = not M.enabled(buf)

  if opts.global then
    vim.g.autoformat = enable
    vim.b[buf].autoformat = nil
  else
    vim.b[buf].autoformat = enable
  end
  M.info(opts)
end

---@param opts? { buf?: integer, global?: boolean }
function M.info(opts)
  opts = opts or {}
  local buf = opts.buf or vim.api.nvim_get_current_buf()
  local scope = opts.global and "globally" or "for this buffer"
  local state = M.enabled(buf) and "enabled" or "disabled"
  vim.notify(("Autoformat **%s** %s"):format(state, scope), vim.log.levels.INFO, { title = "Format" })
end

-- Progress indicator ---------------------------------------------------------
--
-- Every format request goes through M.track(), which returns the completion
-- callback for conform. While at least one request is pending, M.status()
-- returns an animated spinner for the status line. Formatter names come from
-- conform's ConformFormatPre/Post events; an LSP fallback fires neither, so the
-- spinner then reads "LSP".

local SPINNER = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }
local SPINNER_INTERVAL_MS = 80

local pending = 0
---@type table<string, integer> formatter name -> running count
local running = {}
---@type uv.uv_timer_t?
local timer

local function start_timer()
  if timer then
    return
  end
  timer = assert(vim.uv.new_timer())
  timer:start(0, SPINNER_INTERVAL_MS, vim.schedule_wrap(function()
    vim.cmd.redrawstatus()
  end))
end

local function stop_timer()
  if not timer then
    return
  end
  timer:stop()
  timer:close()
  timer = nil
  vim.schedule(function()
    vim.cmd.redrawstatus()
  end)
end

--- Mark a format request as started and return the callback that ends it.
---@param callback? fun(err?: string, did_edit?: boolean) chained after tracking
---@return fun(err?: string, did_edit?: boolean)
function M.track(callback)
  pending = pending + 1
  start_timer()
  local done = false
  return function(err, did_edit)
    if not done then
      done = true
      pending = math.max(pending - 1, 0)
      if pending == 0 then
        running = {}
        stop_timer()
      end
    end
    if callback then
      callback(err, did_edit)
    end
  end
end

---@return boolean
function M.is_running()
  return pending > 0
end

--- Status line text while formatting, e.g. "⠹ pint"; empty otherwise.
---@return string
function M.status()
  if pending == 0 then
    return ""
  end
  local names = vim.tbl_keys(running)
  table.sort(names)
  local label = #names > 0 and table.concat(names, ", ") or "LSP"
  local frame = SPINNER[math.floor(vim.uv.hrtime() / (SPINNER_INTERVAL_MS * 1e6)) % #SPINNER + 1]
  return frame .. " " .. label
end

vim.api.nvim_create_autocmd("User", {
  group = vim.api.nvim_create_augroup("core_format_status", { clear = true }),
  pattern = { "ConformFormatPre", "ConformFormatPost" },
  callback = function(args)
    local name = vim.tbl_get(args.data or {}, "formatter", "name")
    if not name then
      return
    end
    local count = (running[name] or 0) + (args.match == "ConformFormatPre" and 1 or -1)
    running[name] = count > 0 and count or nil
  end,
})

--- Format the buffer with conform, bypassing the autoformat setting.
---@param opts? conform.FormatOpts
function M.format(opts)
  opts = opts or {}
  require("conform").format(
    vim.tbl_extend("force", { async = false, lsp_format = "fallback" }, opts),
    M.track()
  )
end

return M
