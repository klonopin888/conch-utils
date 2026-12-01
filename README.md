# conch-utils

Helpers for [klonopin888/conch](https://github.com/klonopin888/conch): enum argument types, server-fed suggestions, role inheritance, and a `help` command.

> **AI disclosure:** this repository was written by Claude, an AI model by Anthropic. The maintainer directed and closely reviewed the work, and it runs in production.

## Install

Copy `src` next to conch as `conch_utils`. The modules require conch as `script.Parent.Parent.conch`:

```
Packages/
  conch/        -- conch package root, with conch_ui on the client
  conch_utils/  -- this repo's src
```

`default.project.json` maps `src` to `conch_utils` for Rojo.

## API

```luau
local conch = require(Packages.conch)
local conch_utils = require(Packages.conch_utils)
```

### `named_enum(definition)`

An argument type over a fixed or computed set of tokens, with suggestions, fuzzy matching, and selectors such as `@r`.

```luau
local color = conch_utils.named_enum({
	id = 'color',
	type = 'Color',
	options = {
		{ token = 'red', value = Color3.new(1, 0, 0), description = 'Red' },
		{ token = 'blue', value = Color3.new(0, 0, 1) },
	},
	normalize = string.lower,
	selectors = {
		{ token = '@r', description = 'Random color', resolve = function() return Color3.new(math.random(), math.random(), math.random()) end },
	},
})

conch.register('paint', {
	permissions = { 'paint' },
	arguments = function()
		return color
	end,
	callback = function(value: Color3) end,
})
```

`options` may be a function returning the current list. `resolve(token)` accepts tokens outside the list, such as numeric ids. A token that matches no option exactly resolves to the single best-ranked option, or errors.

### `replicated_enum(definition)`

A `named_enum` whose options the server publishes through conch metadata snapshots, so clients get suggestions for server-only data.

```luau
local maps = conch_utils.replicated_enum({ id = 'map', type = 'Map' })

-- server
maps.replace({ { token = 'desert' }, { token = 'forest' } })

-- both sides
conch.register('loadmap', {
	arguments = function()
		return maps.argument
	end,
	callback = function(name: string) end,
})
```

`replace` returns the snapshot version. `disconnect` stops listening for snapshots.

### `register_roles(definitions)`

Sets role permissions with inheritance and returns the resolved permission lists. Unknown parents and cycles error.

```luau
conch_utils.register_roles({
	moderator = { permissions = { 'kick', 'mute' } },
	admin = { inherits = { 'moderator' }, permissions = { 'ban' } },
})
```

### `register_help()`

Registers `help`. Bare `help` prints a table of every command the caller may run: name, aliases, usage, permissions, and description, with overload variants listed below their command. `help <command>` takes a name or alias and prints its usage, argument descriptions, aliases, permissions, and variants.
