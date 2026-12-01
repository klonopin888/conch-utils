local conch = require(script.Parent.Parent.conch)

type Argument = {
	name: string,
	description: string?,
	type: any?,
	varargs: boolean,
}

type Signature = {
	kind: string,
	arguments: { Argument },
	fields: { Signature }?,
}

type Command = {
	name: string,
	description: string?,
	permissions: { string },
	aliases: { string },
	type: Signature,
}

type Row = {
	name: string,
	aliases: string,
	usage: string,
	permissions: string,
	description: string,
	forms: { string },
}

local function is_optional(info: any): boolean
	if not info or info.kind ~= 'union' then
		return false
	end

	for _, field in info.fields do
		if field.kind == 'literal' and field.value == nil then
			return true
		end
	end
	return false
end

local function literal(argument: Argument?): string?
	local info = argument and argument.type
	return if info and info.kind == 'literal' and info.value ~= nil then tostring(info.value) else nil
end

local function format(argument: Argument): string
	local name = literal(argument) or string.gsub(argument.name, '%?$', '')
	if argument.varargs then
		return `<{name}...>`
	elseif is_optional(argument.type) then
		return `[{name}]`
	end
	return `<{name}>`
end

local function join(arguments: { Argument }, first: number, last: number?): string
	local parts = {}
	for index = first, last or #arguments do
		table.insert(parts, format(arguments[index]))
	end
	return table.concat(parts, ' ')
end

local function shared(forms: { Signature }, first: number): number
	local count = math.huge
	for _, form in forms do
		count = math.min(count, #form.arguments)
	end

	local length = 0
	for index = first, count do
		local key = format(forms[1].arguments[index])
		for _, form in forms do
			if format(form.arguments[index]) ~= key then
				return length
			end
		end
		length += 1
	end
	return length
end

local function pad(text: string, width: number): string
	return text .. string.rep(' ', width - #text)
end

local function overloads(forms: { Signature }): (string, { string })
	local tagged = true
	for _, form in forms do
		if not literal(form.arguments[1]) then
			tagged = false
			break
		end
	end

	if not tagged then
		local common = shared(forms, 1)
		local usage = join(forms[1].arguments, 1, common)
		local lines = {}
		for index, form in forms do
			table.insert(lines, `  form {index}: {join(form.arguments, 1)}`)
		end
		return if usage == '' then '<args...>' else `{usage} <args...>`, lines
	end

	local common = shared(forms, 2)
	local usage = { '<variant>' }
	for index = 2, 1 + common do
		table.insert(usage, format(forms[1].arguments[index]))
	end

	local rows = {}
	local width = #'variant'
	local remaining = false

	for _, form in forms do
		local arguments = form.arguments
		local tag = literal(arguments[1])
		local rest = join(arguments, 2 + common)
		remaining = remaining or rest ~= ''
		width = math.max(width, #tag)
		table.insert(rows, { tag = tag, rest = if rest == '' then '-' else rest })
	end

	if remaining then
		table.insert(usage, '<args...>')
	end

	table.sort(rows, function(a, b)
		return a.tag < b.tag
	end)

	local lines = { `  {pad('variant', width)}   args` }
	for _, row in rows do
		table.insert(lines, `  {pad(row.tag, width)}   {row.rest}`)
	end
	return table.concat(usage, ' '), lines
end

local function describe(command: Command): Row
	local signature = command.type
	local usage, forms = '', {}

	if signature.kind == 'command' then
		usage = join(signature.arguments, 1)
	elseif signature.kind == 'intersection' then
		local fields = {}
		for _, field in signature.fields or {} do
			if field.kind == 'command' then
				table.insert(fields, field)
			end
		end
		usage, forms = overloads(fields)
	end

	local aliases = table.clone(command.aliases)
	table.sort(aliases)

	return {
		name = command.name,
		aliases = if #aliases == 0 then '-' else table.concat(aliases, ', '),
		usage = usage,
		permissions = table.concat(command.permissions, ', '),
		description = command.description or '',
		forms = forms,
	}
end

local function showCommand(command: Command)
	local row = describe(command)
	conch.log('info', if row.usage == '' then row.name else `{row.name} {row.usage}`)
	conch.log('normal', row.description)
	if command.type.kind == 'command' then
		for _, arg in command.type.arguments do
			if arg.description and arg.description ~= '' and arg.description ~= arg.name then
				conch.log('normal', `{arg.name}: {arg.description}`)
			end
		end
	end
	if row.aliases ~= '-' then
		conch.log('normal', `Aliases: {row.aliases}`)
	end
	if row.permissions ~= '' then
		conch.log('normal', `Permissions: {row.permissions}`)
	end
	for _, line in row.forms do
		conch.log('normal', line)
	end
end

local function showTable(rows: { Row })
	table.sort(rows, function(a, b)
		return a.name < b.name
	end)

	local widths = { name = #'Name', aliases = #'Aliases', usage = #'Usage', permissions = #'Permissions' }
	for _, row in rows do
		for key, width in widths do
			widths[key] = math.max(width, #row[key])
		end
	end

	conch.log(
		'info',
		`{pad('Name', widths.name)} | {pad('Aliases', widths.aliases)} | {pad('Usage', widths.usage)} | {pad(
			'Permissions',
			widths.permissions
		)} | Description`
	)

	for _, row in rows do
		conch.log(
			'normal',
			`{pad(row.name, widths.name)} | {pad(row.aliases, widths.aliases)} | {pad(row.usage, widths.usage)} | {pad(
				row.permissions,
				widths.permissions
			)} | {row.description}`
		)

		for _, line in row.forms do
			conch.log('normal', line)
		end
	end
end

local function register()
	return conch.register('help', {
		aliases = {},
		permissions = {},
		description = 'Display commands that the executor has access to, or full usage for one command or alias',

		arguments = function()
			return conch.args.opt(conch.args.string('command'))
		end,

		callback = function(name: string?)
			local ctx = conch.get_command_context()
			if not ctx then
				return
			end

			local filter = name and string.lower(name)
			local rows: { Row } = {}
			for _, command: Command in conch.console.commands do
				if not conch.has_permissions(ctx.executor, unpack(command.permissions)) then
					continue
				end
				if not filter then
					table.insert(rows, describe(command))
				elseif command.name == filter or table.find(command.aliases, filter) then
					showCommand(command)
					return
				end
			end

			if filter then
				conch.log('warn', `No available command or alias named "{name}".`)
				return
			end
			showTable(rows)
		end,
	})
end

return {
	register = register,
}
