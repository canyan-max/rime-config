--[[
双向词典释义滤镜 (dict_comment_filter.lua)

功能：
1. 输入中文字词时，在候选词 comment 中显示对应英文释义（基于 CC-CEDICT 词典）。
2. 输入英文单词时，在候选词 comment 中显示对应中文释义（基于 ECDICT 词典）。
3. 日常简明提示：常见语法字优先展示核心用法，普通词保留完整短释义。
4. 安全 UTF-8 分割：杜绝全角标点字节碰撞导致的汉字乱码（黑框问号）。
5. 全局单例缓存（Singleton Cache）：多软件切换零延迟。
6. 与现有候选 comment（错音错字提示、Emoji、拆字编码等）无缝共存。
--]]

local M = {}

-- 日常学习提示，优先常用语法含义；原词典仍保留全部含义和其他读音。
local brief_glosses = {
    ["了"] = "completed action; change of state",
    ["的"] = "possessive / attributive particle",
    ["吗"] = "question particle",
    ["呢"] = "question / continuation particle",
    ["吧"] = "suggestion particle; n. bar",
    ["啊"] = "int. ah; exclamation particle",
}

-- 全局单例缓存：避免每次切换应用/新建 Session 时重复解析大词典导致卡顿
local global_ecdict = nil
local global_cedict = nil
local is_ecdict_loaded = false
local is_cedict_loaded = false

local function load_opencc_dict(name)
    local ok, obj = pcall(Opencc, name)
    if ok and obj then return obj end
    local ok2, obj2 = pcall(Opencc, "opencc/" .. name)
    if ok2 and obj2 then return obj2 end
    return nil
end

local function init_global_dicts(enable_c2e, enable_e2c)
    if enable_e2c and not is_ecdict_loaded then
        is_ecdict_loaded = true
        global_ecdict = load_opencc_dict("ecdict.json")
    end
    if enable_c2e and not is_cedict_loaded then
        is_cedict_loaded = true
        global_cedict = load_opencc_dict("cedict.json")
    end
end

local function is_english(s)
    if not s or s == "" then return false end
    return s:match("^[%a%-%'%s%.%d]+$") ~= nil
end

local function is_chinese(s)
    if not s or s == "" then return false end
    for i = 1, #s do
        if s:byte(i) > 127 then
            return true
        end
    end
    return false
end

-- 按照释义项个数截断，安全处理 UTF-8 字符
local function format_by_count(def_str, max_defs, max_length, is_en_to_zh, brief_length)
    if not def_str or def_str == "" then return "" end

    -- 统一先将 UTF-8 不换行空格 (\194\160) 替换为标准 ASCII 空格，杜绝 Lua 单字节字符类 [%s\194\160] 错切汉字末尾字节 (如“靠”、“帮”、“亮”、“象”等末字节 0xA0)
    local clean_def = def_str:gsub("\194\160", " ")

    -- 英文逗号是解释的一部分，不能当作释义边界。
    local safe_str = clean_def:gsub("；", ";")
    if is_en_to_zh then
        safe_str = safe_str:gsub("，", ";"):gsub("、", ";"):gsub(",", ";")
    end
    local items = {}
    for item in safe_str:gmatch("([^;]+)") do
        local trimmed = item:match("^%s*(.-)%s*$") or ""
        if trimmed ~= "" then
            table.insert(items, trimmed)
        end
    end

    local result
    local has_more = false

    if #items == 0 then
        result = def_str
    else
        local selected = {}
        local separator = is_en_to_zh and "；" or "; "
        local count = max_defs > 0 and math.min(max_defs, #items) or #items
        for i = 1, count do
            local combined = table.concat(selected, separator)
            if #selected > 0 and brief_length and brief_length > 0
                and (utf8.len(combined .. separator .. items[i]) or math.huge) > brief_length then
                break
            end
            table.insert(selected, items[i])
        end
        result = table.concat(selected, separator)
        -- 只展示前几项时不加省略号，避免被误认为当前释义被截断。
    end

    -- 字符长度安全兜底（使用标准 UTF-8 字符计数与截断）
    if max_length and max_length > 0 then
        local ulen = utf8.len(result)
        if ulen and ulen > max_length then
            local byte_offset = utf8.offset(result, max_length + 1)
            if byte_offset then
                result = result:sub(1, byte_offset - 1)
                has_more = true
            end
        elseif not ulen and #result > max_length then
            result = result:sub(1, max_length)
            has_more = true
        end
    end

    if has_more then
        result = result .. "…"
    end

    return result
end

local function lookup(opencc_obj, key)
    if not opencc_obj or not key or key == "" then return nil end
    -- 仅使用 convert_word 进行精确全词匹配（严禁使用 convert_text，以防分词匹配局部子词导致释义错误）
    local ok, res = pcall(function() return opencc_obj:convert_word(key) end)
    if ok and res then
        if type(res) == "table" and #res > 0 then
            local joined = table.concat(res, " ")
            if joined ~= key and joined ~= "" then
                return joined
            end
        elseif type(res) == "string" and res ~= key and res ~= "" then
            return res
        end
    end
    return nil
end

-- 若释义以当前完整输入码的音译开头，则去掉重复的音译说明。
-- 例如输入 sihu、候选为「四胡」时：
--   sihu (or "khuurchir" in Mongolian), a bowed instrument ...
-- 会简化为：
--   a bowed instrument ...
-- 仅在音译与完整输入码一致，且后面确实还有逗号分隔的释义时处理，
-- 避免误删普通英文释义、缩写或专有名词。
local function strip_redundant_romanization(def_str, input_code)
    if not def_str or def_str == "" or not input_code or input_code == "" then
        return def_str
    end

    local clean_def = def_str:gsub("\194\160", " ")
    local normalized_input = input_code:lower():gsub("[^%a%d]", "")
    if normalized_input == "" then return clean_def end

    local romanization, remainder = clean_def:match("^%s*([%a][%a%'%-]*)%s*(.*)$")
    if not romanization or romanization:lower():gsub("[^%a%d]", "") ~= normalized_input then
        return clean_def
    end

    local definition = remainder:match("^%s*%b()%s*,%s*(.+)$")
        or remainder:match("^%s*,%s*(.+)$")
    return definition or clean_def
end

-- 长释义只主动折行一次：优先选择语义边界，其次选择完整单词边界。
-- 后半段保持完整，极长内容仍交给前端按照 max_width 自动换行。
local function wrap_definition(def_str, wrap_width)
    if not def_str or def_str == "" or not wrap_width or wrap_width <= 0 then
        return def_str
    end

    local length = utf8.len(def_str)
    if not length or length <= wrap_width then return def_str end

    local byte_offset = utf8.offset(def_str, wrap_width + 1)
    if not byte_offset then return def_str end

    local head = def_str:sub(1, byte_offset - 1)
    local minimum_break = math.floor(wrap_width * 0.45)
    local break_at = head:match("^.*();%s+")
    if break_at and break_at >= minimum_break then
        local first = def_str:sub(1, break_at)
        local rest = def_str:sub(break_at + 1):gsub("^%s+", "")
        return first .. "\n" .. rest
    end

    break_at = head:match("^.*(),%s+")
    if break_at and break_at >= minimum_break then
        local first = def_str:sub(1, break_at)
        local rest = def_str:sub(break_at + 1):gsub("^%s+", "")
        return first .. "\n" .. rest
    end

    break_at = head:match("^.*()%s+")
    if break_at then
        local first = def_str:sub(1, break_at - 1)
        local rest = def_str:sub(break_at + 1):gsub("^%s+", "")
        return first .. "\n" .. rest
    end

    return def_str
end

function M.init(env)
    local config = env.engine.schema.config
    local ns = env.name_space:gsub("^*", "")
    if ns == "" then ns = "dict_comment_filter" end

    -- 开关配置
    env.enable_c2e = config:get_bool(ns .. "/enable_chinese_to_english")
    if env.enable_c2e == nil then env.enable_c2e = true end

    env.enable_e2c = config:get_bool(ns .. "/enable_english_to_chinese")
    if env.enable_e2c == nil then env.enable_e2c = true end

    -- 释义显示项数（默认保留前 2 条释义，0 表示全部显示）
    env.max_defs = config:get_int(ns .. "/max_defs") or 2
    -- 最大字符长度安全兜底（默认 45 字符，0 表示不截断）
    env.max_length = config:get_int(ns .. "/max_length") or 45
    -- 过长译文整条隐藏，保留候选和原有注释；0 表示不限制显示长度。
    env.max_display_length = config:get_int(ns .. "/max_display_length") or 0
    -- 只限制后续完整释义的追加；第一条即使很长也不从中间截断。
    env.brief_length = config:get_int(ns .. "/brief_length") or 40
    -- 英文释义超过此字符数时智能折行一次；0 表示不主动折行。
    env.wrap_width = config:get_int(ns .. "/wrap_width") or 0

    -- 释义前缀/后缀
    env.comment_prefix = config:get_string(ns .. "/comment_prefix") or " "
    env.comment_suffix = config:get_string(ns .. "/comment_suffix") or ""

    -- 只加载已启用方向的词典；各方向独立缓存，后续会话启用时仍可首次加载。
    init_global_dicts(env.enable_c2e, env.enable_e2c)
    env.ecdict = global_ecdict
    env.cedict = global_cedict
end

function M.func(input, env)
    local context = env.engine.context
    -- 支持通过快捷键或方案菜单全局开关词典释义 (dict_comment)
    local is_dict_on = context:get_option("dict_comment")
    if is_dict_on == false then
        for cand in input:iter() do
            yield(cand)
        end
        return
    end

    for cand in input:iter() do
        local text = cand.text
        local raw_def = nil
        local is_e2c = false

        if env.enable_e2c and env.ecdict and is_english(text) then
            -- 英译中：优先转为小写查询，若未命中则查原词
            local lower_text = text:lower():gsub("^%s+", ""):gsub("%s+$", "")
            raw_def = lookup(env.ecdict, lower_text) or lookup(env.ecdict, text)
            is_e2c = true
        elseif env.enable_c2e and env.cedict and is_chinese(text) then
            -- 中译英
            local clean_text = text:gsub("^%s+", ""):gsub("%s+$", "")
            raw_def = brief_glosses[clean_text] or lookup(env.cedict, clean_text)
            raw_def = strip_redundant_romanization(raw_def, context.input)
            is_e2c = false
        end

        if raw_def and raw_def ~= "" then
            local brief_length = not is_e2c and env.brief_length or nil
            local formatted_def = format_by_count(raw_def, env.max_defs, env.max_length, is_e2c, brief_length)
            if env.max_display_length > 0
                and (utf8.len(formatted_def) or #formatted_def) > env.max_display_length then
                formatted_def = ""
            end
            if not is_e2c then
                formatted_def = wrap_definition(formatted_def, env.wrap_width)
            end
            if formatted_def ~= "" then
                local formatted = env.comment_prefix .. formatted_def .. env.comment_suffix
                if cand.comment and cand.comment ~= "" then
                    cand.comment = cand.comment .. formatted
                else
                    local prefix = env.comment_prefix:match("^%s*(.-)$") or ""
                    cand.comment = prefix .. formatted_def .. env.comment_suffix
                end
            end
        end

        yield(cand)
    end
end

return M
