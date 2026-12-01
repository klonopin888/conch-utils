local enum = require(script.enum)
local help = require(script.help)
local replicated_enum = require(script.replicated_enum)
local roles = require(script.roles)

export type Option<T> = enum.Option<T>
export type Selector<T> = enum.Selector<T>

return {
	named_enum = enum.named,
	replicated_enum = replicated_enum.create,

	register_help = help.register,
	register_roles = roles.register,
}
