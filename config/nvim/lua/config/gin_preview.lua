local M = {}
local views = {}
local updating = false
local line_numbers = vim.api.nvim_create_namespace('GinPreviewLineNumbers')

local function split_diff(lines)
  local left, right = {}, {}
  local removed, added = {}, {}
  local old_note, new_note, previous_prefix
  local old, new, old_left, new_left
  local found_hunk = false
  local function append(before, after)
    left[#left + 1] = before or { text = '' }
    right[#right + 1] = after or { text = '' }
  end
  local function flush()
    for i = 1, math.max(#removed, #added) do
      append(removed[i], added[i])
    end
    if old_note or new_note then
      append(old_note, new_note)
    end
    removed, added = {}, {}
    old_note, new_note = nil, nil
  end
  for i, line in ipairs(lines) do
    local a, ac, b, bc = line:match('^@@ %-(%d+)(,?%d*) %+(%d+)(,?%d*) @@')
    if a then
      flush()
      found_hunk = true
      old, new = tonumber(a), tonumber(b)
      old_left = ac == '' and 1 or tonumber(ac:sub(2))
      new_left = bc == '' and 1 or tonumber(bc:sub(2))
      previous_prefix = nil
      append({ text = line, hl = 'DiffText' }, { text = line, hl = 'DiffText' })
    elseif line:sub(1, 1) == '\\' and old then
      local note = { text = line, hl = 'Comment' }
      if previous_prefix == '-' then
        old_note = note
      elseif previous_prefix == '+' then
        new_note = note
      else
        append(note, note)
      end
    elseif old and (old_left > 0 or new_left > 0) then
      local prefix = line:sub(1, 1)
      local content = line:sub(2)
      previous_prefix = prefix
      if prefix == '-' and old_left > 0 then
        removed[#removed + 1] = { text = content, number = old, source = i, hl = 'DiffDelete' }
        old, old_left = old + 1, old_left - 1
      elseif prefix == '+' and new_left > 0 then
        added[#added + 1] = { text = content, number = new, source = i, hl = 'DiffAdd' }
        new, new_left = new + 1, new_left - 1
      elseif prefix == ' ' and old_left > 0 and new_left > 0 then
        flush()
        append({ text = content, number = old, source = i }, { text = content, number = new, source = i })
        old, new, old_left, new_left = old + 1, new + 1, old_left - 1, new_left - 1
      end
    end
  end
  flush()
  if found_hunk then
    return { left = left, right = right }
  end
end

local function set_lines(buf, rows)
  local lines = {}
  local width = 1
  for i, row in ipairs(rows) do
    lines[i] = row.text
    if row.number then
      width = math.max(width, #tostring(row.number))
    end
  end
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_clear_namespace(buf, line_numbers, 0, -1)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  for i, row in ipairs(rows) do
    if row.number or row.hl then
      local opts = { line_hl_group = row.hl }
      if row.number then
        opts.virt_text = { { string.format('%' .. width .. 'd │ ', row.number), 'LineNr' } }
        opts.virt_text_pos = 'inline'
      end
      vim.api.nvim_buf_set_extmark(buf, line_numbers, i - 1, 0, opts)
    end
  end
  vim.bo[buf].modifiable = false
end

local function valid(win)
  return win and vim.api.nvim_win_is_valid(win)
end

local function close(status)
  local view = views[status]
  if not view then
    return
  end
  views[status] = nil
  vim.api.nvim_del_augroup_by_id(view.group)
  if valid(view.right) then
    vim.api.nvim_win_close(view.right, false)
  end
  if valid(view.preview) then
    vim.api.nvim_win_close(view.preview, false)
  end
  if valid(status) then
    vim.api.nvim_win_set_config(status, view.original)
    vim.api.nvim_set_current_win(status)
  end
end

local function top_line(win)
  return vim.api.nvim_win_call(win, function()
    return vim.fn.line('w0')
  end)
end

local function sync_scroll(view, win)
  if not valid(view.right) then
    return
  end
  local other = win == view.right and view.preview or view.right
  if not valid(other) then
    return
  end
  local top = top_line(win)
  if top_line(other) == top then
    return
  end
  vim.api.nvim_win_call(other, function()
    local saved = vim.fn.winsaveview()
    saved.lnum = math.max(top, math.min(saved.lnum, top + vim.api.nvim_win_get_height(other) - 1))
    saved.topline = top
    vim.fn.winrestview(saved)
  end)
end

local function scroll(view, direction)
  local win = view.right or view.preview
  if not valid(win) then
    return
  end
  local key = vim.keycode(direction > 0 and '<C-e>' or '<C-y>')
  local count = math.max(1, math.floor(vim.api.nvim_win_get_height(win) / 2))
  vim.api.nvim_win_call(win, function()
    vim.cmd.normal({ count .. key, bang = true })
  end)
  sync_scroll(view, win)
end

local function layout(status, view)
  local width = math.max(4, math.floor(vim.o.columns * 0.85))
  local total = math.max(6, math.floor((vim.o.lines - vim.o.cmdheight) * 0.85))
  local top = math.max(2, math.floor((total - 4) * 0.3))
  local row = math.max(0, math.floor((vim.o.lines - vim.o.cmdheight - total) / 2))
  local col = math.floor((vim.o.columns - width) / 2)
  vim.api.nvim_win_set_config(status, {
    relative = 'editor',
    row = row,
    col = col,
    width = width,
    height = top,
  })
  local paired = valid(view.right)
  local left = paired and math.floor((width - 2) / 2) or width
  local lower = {
    relative = 'editor',
    row = row + top + 2,
    col = col,
    width = left,
    height = math.max(1, total - top - 4),
  }
  vim.api.nvim_win_set_config(view.preview, lower)
  if paired then
    lower.col = col + left + 2
    lower.width = width - left - 2
    vim.api.nvim_win_set_config(view.right, lower)
  end
end

local function open_window(buf)
  local win = vim.api.nvim_open_win(buf, false, {
    relative = 'editor',
    row = 0,
    col = 0,
    width = 1,
    height = 1,
    style = 'minimal',
    border = 'rounded',
  })
  vim.wo[win].scrolloff = 0
  return win
end

local function remove_right(view)
  local right = view.right
  view.right = nil
  if valid(right) then
    vim.api.nvim_win_close(right, false)
  end
end

function M.edit_target(status)
  local floating = vim.api.nvim_win_get_config(status).relative ~= ''
  local target = floating and vim.w[status].gin_origin_win or status
  if valid(target) and vim.api.nvim_win_get_config(target).relative == '' then
    return target
  end
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_config(win).relative == '' then
      return win
    end
  end
end

local function show_file(status, target, file, cursor)
  vim.api.nvim_win_set_buf(target, file)
  if cursor then
    vim.api.nvim_win_set_cursor(target, cursor)
  end
  close(status)
  if valid(status) then
    vim.api.nvim_win_close(status, false)
  end
  vim.api.nvim_set_current_win(target)
end

local function jump(status, view, side)
  local win = vim.api.nvim_get_current_win()
  local cursor = vim.api.nvim_win_get_cursor(win)
  local row = view.rows[side][cursor[1]]
  local target = M.edit_target(status)
  if not row or not row.source or not target or not vim.api.nvim_buf_is_valid(view.raw) then
    return
  end
  local preview_buf = vim.api.nvim_win_get_buf(win)
  local saved = vim.fn.winsaveview()
  updating = true
  vim.bo[preview_buf].bufhidden = 'hide'
  local ok, err = pcall(function()
    vim.api.nvim_win_set_buf(win, view.raw)
    local source = vim.api.nvim_buf_get_lines(view.raw, row.source - 1, row.source, false)[1]
    if not source or source:sub(2) ~= row.text then
      vim.notify('Refresh the Gin preview before jumping to this line', vim.log.levels.INFO)
      return
    end
    vim.api.nvim_win_set_cursor(win, { row.source, cursor[2] })
    vim.fn['denops#request']('gin', 'diff:diffjump:' .. (side == 'left' and 'old' or 'new'), {})
    local file = vim.api.nvim_win_get_buf(win)
    if file ~= view.raw then
      show_file(status, target, file, vim.api.nvim_win_get_cursor(win))
    end
  end)
  if valid(win) then
    vim.api.nvim_win_set_buf(win, preview_buf)
    vim.fn.winrestview(saved)
    vim.bo[preview_buf].bufhidden = 'wipe'
  elseif vim.api.nvim_buf_is_valid(preview_buf) then
    vim.api.nvim_buf_delete(preview_buf, {})
  end
  updating = false
  if not ok then
    vim.notify(tostring(err), vim.log.levels.ERROR)
  end
end

local function show_rows(status, view, win, side, rows, title)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = 'wipe'
  set_lines(buf, rows)
  vim.api.nvim_win_set_buf(win, buf)
  vim.api.nvim_win_set_config(win, { title = title, title_pos = 'center' })
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].wrap = false
  vim.wo[win].foldenable = false
  vim.wo[win].scrolloff = 0
  vim.keymap.set('n', 'q', function()
    close(status)
  end, { buffer = buf, silent = true })
  vim.keymap.set('n', '<Tab>', function()
    vim.api.nvim_set_current_win(status)
  end, { buffer = buf, silent = true })
  if side then
    vim.keymap.set('n', '<CR>', function()
      jump(status, view, side)
    end, { buffer = buf, silent = true })
    vim.keymap.set('n', 'g<CR>', function()
      jump(status, view, 'left')
    end, { buffer = buf, silent = true })
    vim.keymap.set('n', '<C-g><CR>', function()
      jump(status, view, 'right')
    end, { buffer = buf, silent = true })
    vim.keymap.set('n', '<S-Tab>', function()
      local other = side == 'left' and view.right or view.preview
      if valid(other) then
        vim.api.nvim_set_current_win(other)
      end
    end, { buffer = buf, silent = true, desc = 'Focus other Gin diff pane' })
  end
end

local function open(kind)
  local status = vim.api.nvim_get_current_win()
  if vim.api.nvim_win_get_config(status).relative == '' then
    vim.notify('Open GinStatus with GinFloat to use the preview', vim.log.levels.INFO)
    return
  end
  local line = vim.api.nvim_get_current_line()
  local is_file = line:sub(1, 1) ~= '#' and #line >= 4
  local untracked = line:sub(1, 2) == '??'
  local action = untracked and 'edit:local:edit' or ('diff:' .. (kind or 'smart') .. ':edit')
  local buf = vim.api.nvim_get_current_buf()
  local cursor = vim.api.nvim_win_get_cursor(status)
  local view = views[status]
  if not view then
    view = { original = vim.api.nvim_win_get_config(status) }
    views[status] = view
    view.preview = open_window(buf)
    view.group = vim.api.nvim_create_augroup('GinPreview' .. status, { clear = true })
    vim.api.nvim_create_autocmd('WinClosed', {
      group = view.group,
      callback = function(event)
        local win = tonumber(event.match)
        if win == status or win == view.preview or win == view.right then
          vim.schedule(function()
            if views[status] == view then
              close(status)
            end
          end)
        end
      end,
    })
    vim.api.nvim_create_autocmd('WinScrolled', {
      group = view.group,
      callback = function(event)
        local win = tonumber(event.match)
        if not updating and valid(win) and (win == view.preview or win == view.right) then
          sync_scroll(view, win)
        end
      end,
    })
    vim.api.nvim_create_autocmd('VimResized', {
      group = view.group,
      callback = function()
        if valid(status) and valid(view.preview) then
          layout(status, view)
        end
      end,
    })
  end
  layout(status, view)
  view.raw, view.rows = nil, nil
  if not is_file then
    remove_right(view)
    show_rows(status, view, view.preview, nil, { { text = 'Select a file to preview its diff.' } }, ' Diff ')
    layout(status, view)
    return
  end
  vim.api.nvim_set_current_win(view.preview)
  vim.api.nvim_win_set_buf(view.preview, buf)
  vim.api.nvim_win_set_cursor(view.preview, cursor)
  local ok, err = pcall(vim.fn['denops#request'], 'gin', 'action:action:' .. action, { buf })
  if valid(status) then
    vim.api.nvim_set_current_win(status)
  end
  if not ok then
    close(status)
    vim.notify(tostring(err), vim.log.levels.ERROR)
    return
  end
  if not valid(view.preview) then
    return
  end
  local result = vim.api.nvim_win_get_buf(view.preview)
  if result == buf then
    remove_right(view)
    show_rows(status, view, view.preview, nil, { { text = 'No preview available.' } }, ' Diff ')
  elseif untracked then
    remove_right(view)
    vim.api.nvim_win_set_config(view.preview, { title = ' New file (content) ', title_pos = 'center' })
    vim.wo[view.preview].number = true
    vim.wo[view.preview].relativenumber = false
  else
    local lines = vim.api.nvim_buf_get_lines(result, 0, -1, false)
    local rows = split_diff(lines)
    if rows then
      view.raw, view.rows = result, rows
      show_rows(status, view, view.preview, 'left', rows.left, ' Before ')
      if not valid(view.right) then
        view.right = open_window(vim.api.nvim_win_get_buf(view.preview))
      end
      show_rows(status, view, view.right, 'right', rows.right, ' After ')
    else
      remove_right(view)
      show_rows(
        status,
        view,
        view.preview,
        nil,
        vim.tbl_map(function(text)
          return { text = text }
        end, lines),
        ' Diff '
      )
    end
  end
  layout(status, view)
end

function M.open(kind)
  if updating then
    return
  end
  updating = true
  local ok, err = pcall(open, kind)
  updating = false
  if not ok then
    vim.notify(tostring(err), vim.log.levels.ERROR)
  end
end

function M.edit_file()
  if updating then
    return
  end
  local status = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_get_current_buf()
  local cursor = vim.api.nvim_win_get_cursor(status)
  local line = vim.api.nvim_get_current_line()
  if line:sub(1, 1) == '#' or #line < 4 then
    return
  end
  local floating = vim.api.nvim_win_get_config(status).relative ~= ''
  local target = M.edit_target(status)
  if not target then
    return
  end
  updating = true
  local ok, err = pcall(function()
    vim.fn['denops#request']('gin', 'action:action:edit:local:edit', { buf })
    local file = vim.api.nvim_get_current_buf()
    if file == buf then
      return
    end
    if floating then
      show_file(status, target, file)
    end
  end)
  if not ok and valid(status) then
    vim.api.nvim_win_set_buf(status, buf)
    vim.api.nvim_win_set_cursor(status, cursor)
    vim.api.nvim_set_current_win(status)
  end
  updating = false
  if not ok then
    vim.notify(tostring(err), vim.log.levels.ERROR)
  end
end

function M.setup(buf)
  vim.keymap.set('n', '<CR>', M.edit_file, { buffer = buf, silent = true, desc = 'Open file in editing window' })
  local group = vim.api.nvim_create_augroup('GinAutoPreview' .. buf, { clear = true })
  local generation = 0
  local function queue()
    if updating then
      return
    end
    local win = vim.api.nvim_get_current_win()
    for _, view in pairs(views) do
      if view.preview == win then
        return
      end
    end
    if vim.api.nvim_get_current_buf() ~= buf or vim.api.nvim_win_get_config(win).relative == '' then
      return
    end
    generation = generation + 1
    local ticket = generation
    vim.defer_fn(function()
      if ticket ~= generation or updating or not valid(win) then
        return
      end
      if vim.api.nvim_get_current_win() ~= win or vim.api.nvim_win_get_buf(win) ~= buf then
        return
      end
      M.open()
    end, 120)
  end
  vim.api.nvim_create_autocmd({ 'CursorMoved', 'BufWinEnter', 'TextChanged' }, {
    group = group,
    buffer = buf,
    callback = queue,
  })
  queue()
  vim.keymap.set('n', 'p', function()
    M.open()
  end, { buffer = buf, nowait = true, desc = 'Preview diff below' })
  vim.keymap.set('n', 'gS', function()
    M.open('cached')
  end, { buffer = buf, desc = 'Preview staged diff' })
  vim.keymap.set('n', 'gU', function()
    M.open('local')
  end, { buffer = buf, desc = 'Preview unstaged diff' })
  vim.keymap.set('n', '<Tab>', function()
    local view = views[vim.api.nvim_get_current_win()]
    if view and valid(view.preview) then
      vim.api.nvim_set_current_win(view.right or view.preview)
    end
  end, { buffer = buf, desc = 'Focus Gin preview' })
  vim.keymap.set('n', '<S-Tab>', function()
    local view = views[vim.api.nvim_get_current_win()]
    if view and valid(view.preview) then
      vim.api.nvim_set_current_win(view.preview)
    end
  end, { buffer = buf, desc = 'Focus left Gin preview pane' })
  for key, direction in pairs({ ['<C-d>'] = 1, ['<C-u>'] = -1 }) do
    vim.keymap.set('n', key, function()
      local view = views[vim.api.nvim_get_current_win()]
      if not view then
        return key
      end
      vim.schedule(function()
        if views[vim.api.nvim_get_current_win()] == view then
          scroll(view, direction)
        end
      end)
      return '<Ignore>'
    end, { buffer = buf, expr = true, desc = direction > 0 and 'Scroll Gin preview down' or 'Scroll Gin preview up' })
  end
end

return M
