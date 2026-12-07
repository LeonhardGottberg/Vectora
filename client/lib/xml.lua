local M = {}

local find, sub, byte, gsub, format = string.find, string.sub, string.byte, string.gsub, string.format
local concat = table.concat

local NAMED <const> = { lt = '<', gt = '>', amp = '&', quot = '"', apos = "'" }

local function decodeEntities(s)
    if not find(s, '&', 1, true) then return s end
    return (gsub(s, '&(#?[xX]?)(%w+);', function(prefix, body)
        if prefix == '' then
            return NAMED[body] or ('&' .. body .. ';')
        end
        local code
        if prefix == '#' then
            code = tonumber(body, 10)
        elseif prefix == '#x' or prefix == '#X' then
            code = tonumber(body, 16)
        else
            return '&' .. prefix .. body .. ';'
        end
        if code and code >= 0 and code <= 0x10FFFF then return utf8.char(code) end
        return '&' .. prefix .. body .. ';'
    end))
end
M.decodeEntities = decodeEntities

local ESC <const> = { ['&'] = '&amp;', ['<'] = '&lt;', ['>'] = '&gt;', ['"'] = '&quot;', ["'"] = '&apos;' }

function M.escape(s)
    return (gsub(tostring(s), '[&<>"\']', ESC))
end

local function lineOf(s, pos)
    local n = 1
    for _ in sub(s, 1, pos):gmatch('\n') do n = n + 1 end
    return n
end

local function newNode(name)
    return { name = name, attr = {}, children = {}, _text = nil }
end

local function appendText(node, piece)
    if piece == '' then return end
    local t = node._text
    if not t then
        node._text = { piece }
    else
        t[#t + 1] = piece
    end
end

function M.parse(s, opts)
    if type(s) ~= 'string' then return nil, VX.L('xml.err.notString') end
    local yieldEvery = opts and opts.yield and (opts.yieldEvery or 2000) or nil
    local yieldFn = opts and opts.yield
    local tags = 0

    if byte(s, 1) == 0xEF and byte(s, 2) == 0xBB and byte(s, 3) == 0xBF then s = sub(s, 4) end

    local doc = newNode('#document')
    local stack = { doc }
    local top = doc
    local pos, len = 1, #s

    local function fail(key, vars, at)
        vars = vars or {}
        vars.line = lineOf(s, at or pos)
        vars.msg = VX.L(key, vars)
        return nil, VX.L('xml.err.line', vars)
    end

    while pos <= len do
        local lt = find(s, '<', pos, true)
        if not lt then
            appendText(top, decodeEntities(sub(s, pos)))
            break
        end
        if lt > pos then
            appendText(top, decodeEntities(sub(s, pos, lt - 1)))
        end

        local c = byte(s, lt + 1)

        if c == 63 then
            local e = find(s, '?>', lt + 2, true)
            if not e then return fail('xml.err.pi', nil, lt) end
            pos = e + 2

        elseif c == 33 then
            if sub(s, lt, lt + 3) == '<!--' then
                local e = find(s, '-->', lt + 4, true)
                if not e then return fail('xml.err.comment', nil, lt) end
                pos = e + 3
            elseif sub(s, lt, lt + 8) == '<![CDATA[' then
                local e = find(s, ']]>', lt + 9, true)
                if not e then return fail('xml.err.cdata', nil, lt) end
                appendText(top, sub(s, lt + 9, e - 1))
                pos = e + 3
            else
                local e = find(s, '>', lt + 2, true)
                if not e then return fail('xml.err.decl', nil, lt) end
                pos = e + 1
            end

        elseif c == 47 then
            local _, e, name = find(s, '^</([%w_:%.%-]+)%s*>', lt)
            if not name then return fail('xml.err.endTag', nil, lt) end
            if name ~= top.name then
                return fail('xml.err.mismatch', { name = name, open = top.name }, lt)
            end
            if top._text then top.text = concat(top._text) end
            top._text = nil
            stack[#stack] = nil
            top = stack[#stack]
            pos = e + 1

        else
            local _, e, name = find(s, '^<([%w_:%.%-]+)', lt)
            if not name then return fail('xml.err.tag', nil, lt) end
            local node = newNode(name)
            local p = e + 1

            while true do
                local _, ae, key, _, val = find(s, '^%s+([%w_:%.%-]+)%s*=%s*(["\'])(.-)%2', p)
                if not key then break end
                node.attr[key] = decodeEntities(val)
                p = ae + 1
            end

            local _, te, slash = find(s, '^%s*(/?)>', p)
            if not te then return fail('xml.err.tagOpen', { name = name }, lt) end

            top.children[#top.children + 1] = node
            if yieldEvery then
                tags = tags + 1
                if tags % yieldEvery == 0 then yieldFn() end
            end
            if slash == '' then
                stack[#stack + 1] = node
                top = node
            end
            pos = te + 1
        end
    end

    if #stack > 1 then
        return fail('xml.err.unclosed', { name = top.name }, len)
    end

    local root
    for _, ch in ipairs(doc.children) do
        if root then return nil, VX.L('xml.err.multiRoot') end
        root = ch
    end
    if not root then return nil, VX.L('xml.err.noRoot') end
    return root
end

function M.find(node, name)
    if not node then return nil end
    for _, ch in ipairs(node.children) do
        if ch.name == name then return ch end
    end
    return nil
end

function M.findAll(node, name)
    local out = {}
    if not node then return out end
    for _, ch in ipairs(node.children) do
        if ch.name == name then out[#out + 1] = ch end
    end
    return out
end

function M.path(node, ...)
    for i = 1, select('#', ...) do
        node = M.find(node, (select(i, ...)))
        if not node then return nil end
    end
    return node
end

function M.text(node)
    if not node or not node.text then return nil end
    return (node.text:match('^%s*(.-)%s*$'))
end

function M.attr(node, key, default)
    if not node then return default end
    local v = node.attr[key]
    if v == nil then return default end
    return v
end

function M.attrNum(node, key, default)
    return tonumber(M.attr(node, key)) or default
end

function M.value(node, default)
    return M.attr(node, 'value', default)
end

function M.num(n, decimals)
    if type(n) ~= 'number' or n ~= n or n == math.huge or n == -math.huge then return '0' end
    if math.type(n) == 'integer' then return tostring(n) end
    local s = format('%.' .. (decimals or 6) .. 'f', n)
    s = s:gsub('(%..-)0+$', '%1'):gsub('%.$', '')
    if s == '-0' then s = '0' end
    return s
end

local function attrString(attrs)
    if not attrs then return '' end
    local parts = {}
    for _, kv in ipairs(attrs) do
        local v = kv[2]
        parts[#parts + 1] = format(' %s="%s"', kv[1], type(v) == 'number' and M.num(v, kv[3]) or M.escape(v))
    end
    return concat(parts)
end

local Writer = {}
Writer.__index = Writer

function M.newWriter(indent)
    return setmetatable({ buf = {}, stack = {}, indent = indent or '\t' }, Writer)
end

function Writer:_pad()
    return self.indent:rep(#self.stack)
end

function Writer:declaration()
    self.buf[#self.buf + 1] = '<?xml version="1.0" encoding="UTF-8"?>\n'
    return self
end

function Writer:open(tag, attrs)
    self.buf[#self.buf + 1] = format('%s<%s%s>\n', self:_pad(), tag, attrString(attrs))
    self.stack[#self.stack + 1] = tag
    return self
end

function Writer:close()
    local tag = table.remove(self.stack)
    assert(tag, 'Writer:close ohne offenes Tag')
    self.buf[#self.buf + 1] = format('%s</%s>\n', self:_pad(), tag)
    return self
end

function Writer:leaf(tag, attrs)
    self.buf[#self.buf + 1] = format('%s<%s%s />\n', self:_pad(), tag, attrString(attrs))
    return self
end

function Writer:text(tag, value, attrs)
    local v = type(value) == 'number' and M.num(value) or M.escape(value)
    self.buf[#self.buf + 1] = format('%s<%s%s>%s</%s>\n', self:_pad(), tag, attrString(attrs), v, tag)
    return self
end

function Writer:value(tag, v)
    return self:leaf(tag, { { 'value', v } })
end

function Writer:raw(s)
    self.buf[#self.buf + 1] = self:_pad() .. s .. '\n'
    return self
end

function Writer:finish()
    assert(#self.stack == 0, 'Writer:finish mit offenen Tags: ' .. concat(self.stack, ', '))
    return concat(self.buf)
end

VX.Xml = M
