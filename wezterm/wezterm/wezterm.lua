local wezterm = require 'wezterm'
return {
	adjust_window_size_when_changing_font_size = false,
	-- color_scheme = 'termnial.sexy',
	-- T3 Chat (dark), the same palette as T3 Code and the rest of the desktop
	color_schemes = {
		['T3 Chat'] = {
			foreground = '#f9f8fb',
			background = '#1f1a24',
			cursor_bg = '#db2777',
			cursor_fg = '#f9f8fb',
			cursor_border = '#db2777',
			selection_bg = '#463753',
			selection_fg = '#f9f8fb',
			scrollbar_thumb = '#302029',
			split = '#322028',
			ansi = { '#362d3d', '#f43f5e', '#86efac', '#fbbf24', '#a5b4fc', '#f472b6', '#5eead4', '#e7d0dd' },
			brights = { '#6e6577', '#fb7185', '#bbf7d0', '#fde68a', '#c7d2fe', '#f9a8d4', '#99f6e4', '#f9f8fb' },
		},
	},
	color_scheme = 'T3 Chat',
	enable_tab_bar = false,
	font_size = 16.0,
	font = wezterm.font('JetBrains Mono'),
	-- window_background_image_hsb = {
	-- 	brightness = 0.01,
	-- 	hue = 1.0,
	-- 	saturation = 0.5,
	-- },
	-- window_background_opacity = 0.92,
	window_background_opacity = 1.0,
	-- window_background_opacity = 0.78,
	-- window_background_opacity = 0.20,
	window_decorations = 'RESIZE',
	keys = {
		{
			key = 'q',
			mods = 'CTRL',
			action = wezterm.action.ToggleFullScreen,
		},
		{
			key = '\'',
			mods = 'CTRL',
			action = wezterm.action.ClearScrollback 'ScrollbackAndViewport',
		},
	},
	mouse_bindings = {
	  -- Ctrl-click will open the link under the mouse cursor
	  {
	    event = { Up = { streak = 1, button = 'Left' } },
	    mods = 'CTRL',
	    action = wezterm.action.OpenLinkAtMouseCursor,
	  },
	},
}
