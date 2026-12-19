-- Compatibility for cores predating Card.GetCardType. A monster treated as
-- a spell still counts as a monster card unless a CARD_TYPE effect changes it.
if not Card.GetCardType then
    local add, remove, change = EFFECT_ADD_CARD_TYPE, EFFECT_REMOVE_CARD_TYPE, EFFECT_CHANGE_CARD_TYPE
    local resolving = {}
    local function initialSingle(e)
        return e:IsHasType(EFFECT_TYPE_SINGLE) and e:IsHasProperty(EFFECT_FLAG_INITIAL)
            and e:IsHasProperty(EFFECT_FLAG_SINGLE_RANGE)
    end
    local function before(a, b)
        local x, y = initialSingle(a), initialSingle(b)
        if x ~= y then return x end
        return a:GetFieldID() < b:GetFieldID()
    end
    function Card.GetCardType(c)
        if resolving[c] then return resolving[c] end
        local t = c:GetOriginalType()
        if not add then return t end
        -- Effect conditions and values can query the same card recursively.
        resolving[c] = t
        local effects = {}
        for _, code in ipairs({add, remove, change}) do
            for _, e in ipairs({c:IsHasEffect(code)}) do effects[#effects+1] = e end
        end
        table.sort(effects, before)
        for _, e in ipairs(effects) do
            local v = e:GetValue()
            if type(v) == "function" then v = v(e, c) end
            if e:GetCode() == add then t = t | v
            elseif e:GetCode() == remove then t = t & ~v
            else t = v end
            resolving[c] = t
        end
        resolving[c] = nil
        return t
    end
end
if not Card.IsCardType then
    function Card.IsCardType(c, mask) return (c:GetCardType() & mask) ~= 0 end
end
if not Card.IsAllCardTypes then
    function Card.IsAllCardTypes(c, mask) return (c:GetCardType() & mask) == mask end
end
