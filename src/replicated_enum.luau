local conch = require(script.Parent.Parent.conch)
local enum = require(script.Parent.enum)

export type Definition<T> = {
	id: string,
	channel: string?,
	type: string,
	name: string?,
	description: string?,
	normalize: ((string) -> string)?,
	resolve: ((token: string) -> T?)?,
	selectors: { enum.Selector<T> }?,
}

local function create<T>(definition: Definition<T>)
	local channel = definition.channel or definition.id
	local cached: { enum.Option<T> } = {}

	local disconnect = conch.subscribe_metadata(channel, function(snapshot)
		cached = snapshot or {}
	end)

	return {
		argument = enum.named({
			id = definition.id,
			type = definition.type,
			name = definition.name,
			description = definition.description,
			normalize = definition.normalize,
			resolve = definition.resolve,
			selectors = definition.selectors,
			options = function()
				return cached
			end,
		}),
		disconnect = disconnect,
		replace = function(options: { enum.Option<T> }): number
			return conch.set_metadata_snapshot(channel, options)
		end,
	}
end

return {
	create = create,
}
