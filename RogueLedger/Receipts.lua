local _, addon = ...

-- Match only the exact client format supplied by the caller.
local function escape(s)
    return (s:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"))
end

local function formatPattern(template, kind, capture)
    if type(template) ~= "string" then return nil end
    local first, last = template:find("%%1%$" .. kind)
    if not first then first, last = template:find("%%" .. kind) end
    if not first then return nil end
    return escape(template:sub(1, first-1)) .. capture .. escape(template:sub(last+1))
end

local function clean(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%s+", " "):match("^%s*(.-)%s*$"))
end

function addon.coinParser(gold, silver, copper, personal)
    local units = {
        formatPattern(gold, "d", "(%d+)"),
        formatPattern(silver, "d", "(%d+)"),
        formatPattern(copper, "d", "(%d+)"),
    }
    local scales = {10000, 100, 1}
    local receipt = formatPattern(personal, "s", "(.+)")
    return function(text, isReceipt)
        if issecretvalue and issecretvalue(text) then return nil end
        if type(text) ~= "string" or #text > 256 then return nil end
        text = clean(text)
        if isReceipt then
            if not receipt then return nil end
            text = text:match("^" .. receipt .. "$") or
                text:match("^" .. receipt .. "%.$")
            if not text then return nil end
            text = clean(text):gsub("%.$", "")
        end
        local total, previous = 0, 0
        while text ~= "" do
            local matched = false
            for index = previous + 1, 3 do
                local pattern = units[index]
                if pattern then
                    local _, last, digits = text:find("^" .. pattern)
                    if last then
                        local n = tonumber(digits)
                        if n > 999999 or (index > 1 and n > 99) then return nil end
                        total = total + n * scales[index]
                        previous, matched = index, true
                        text = text:sub(last+1):gsub("^[ ,]+", "")
                        break
                    end
                end
            end
            if not matched then return nil end
        end
        if total > 0 then return total end
    end
end
