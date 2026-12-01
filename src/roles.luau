local conch = require(script.Parent.Parent.conch)

export type Definition = {
	inherits: { string }?,
	permissions: { string }?,
}

local function register(definitions: { [string]: Definition }): { [string]: { string } }
	local resolved: { [string]: { string } } = {}
	local visiting: { [string]: true } = {}

	local function resolve(name: string): { string }
		local cached = resolved[name]
		if cached then
			return cached
		end

		local definition = definitions[name]
		assert(definition, `unknown role "{name}"`)
		assert(not visiting[name], `role inheritance cycle at "{name}"`)
		visiting[name] = true

		local permissions = {}
		local function append(permission: string)
			if not table.find(permissions, permission) then
				table.insert(permissions, permission)
			end
		end

		for _, parent in definition.inherits or {} do
			for _, permission in resolve(parent) do
				append(permission)
			end
		end
		for _, permission in definition.permissions or {} do
			append(permission)
		end

		visiting[name] = nil
		resolved[name] = permissions
		return permissions
	end

	for name in definitions do
		conch.set_role_permissions(name, unpack(resolve(name)))
	end
	return resolved
end

return {
	register = register,
}
