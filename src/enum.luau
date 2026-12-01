local conch = require(script.Parent.Parent.conch)

export type Option<T> = {
	token: string,
	value: T?,
	display: string?,
	description: string?,
	type: string?,
}

export type Selector<T> = {
	token: string,
	display: string?,
	description: string?,
	type: string?,
	resolve: (token: string) -> T?,
}

export type Definition<T> = {
	id: string,
	type: string,
	name: string?,
	description: string?,
	options: { Option<T> } | () -> { Option<T> },
	normalize: ((string) -> string)?,
	resolve: ((token: string) -> T?)?,
	selectors: { Selector<T> }?,
}

local function identity(value: string): string
	return value
end

local function text(value: unknown): string?
	if typeof(value) == 'string' then
		return value
	elseif typeof(value) == 'number' then
		return tostring(value)
	end
	return nil
end

local function named<T>(definition: Definition<T>): any
	local normalize = definition.normalize or identity
	local selectors = definition.selectors or {}
	local options = definition.options

	local function list(): { Option<T> }
		return if typeof(options) == 'function' then options() else options
	end

	local function buildSuggestions(includeSelectors: boolean)
		local result = {}
		local function append(entry: Option<T> | Selector<T>)
			local shown = entry.display or entry.token
			table.insert(result, {
				kind = nil,
				text = entry.token,
				display = shown,
				metadata = if entry.description or entry.type
					then {
						name = shown,
						description = entry.description or '',
						type = entry.type or definition.type,
					}
					else nil,
			})
		end

		if includeSelectors then
			for _, selector in selectors do
				append(selector)
			end
		end
		for _, option in list() do
			append(option)
		end
		return result
	end

	local function exact(token: string): (boolean, T?)
		local normalized = normalize(token)
		for _, selector in selectors do
			if normalize(selector.token) == normalized then
				local value = selector.resolve(normalized)
				return value ~= nil, value
			end
		end

		local value = definition.resolve and definition.resolve(normalized)
		if value ~= nil then
			return true, value
		end

		for _, option in list() do
			if normalize(option.token) == normalized then
				return true, if option.value ~= nil then option.value else option.token :: any
			end
		end
		return false, nil
	end

	local function fuzzy(token: string): string?
		local normalized = normalize(token)
		if normalized == '' or tonumber(normalized) then
			return nil
		end

		local ranked = conch.rank_suggestions(normalized, buildSuggestions(false))
		return if #ranked == 1 then ranked[1].text else nil
	end

	local function contains(token: string): boolean
		local normalized = normalize(token)
		for _, selector in selectors do
			if normalize(selector.token) == normalized then
				return true
			end
		end
		if definition.resolve and definition.resolve(normalized) ~= nil then
			return true
		end
		for _, option in list() do
			if normalize(option.token) == normalized then
				return true
			end
		end
		return fuzzy(token) ~= nil
	end

	local strange_type = conch.register_strange_type({
		id = definition.id,
		type = definition.type,
		convert = function(value)
			local token = text(value)
			if not token then
				error(`expected {definition.type}, got {typeof(value)}`)
			end

			local found, resolved = exact(token)
			if found then
				return resolved
			end

			local guess = fuzzy(token)
			if guess then
				found, resolved = exact(guess)
			end
			if not found then
				error(`unknown {definition.type} "{token}"`)
			end
			return resolved
		end,
		match = function(value)
			return text(value) ~= nil
		end,
		exact_match = function(value)
			local token = text(value)
			return token ~= nil and contains(token)
		end,
		suggestions = function()
			return buildSuggestions(true)
		end,
	})

	return conch.wrap_type(strange_type, definition.name or definition.type, definition.description)
end

return {
	named = named,
}
