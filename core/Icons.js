.pragma library

// The glyph for each kind of row in the menus and settings, one per meaning and
// the same ones as in Hatchway. All are in the menu's Nerd Font.

var GLYPHS = {
  back: "\uf060",         // nf-fa-arrow_left
  next: "\uf054",         // nf-fa-chevron_right
  check: "\uf00c",        // nf-fa-check
  openNew: "\uf2d2",      // nf-fa-window_restore
  window: "\uf2d0",       // nf-fa-window_maximize
  minimize: "\uf2d1",     // nf-fa-window_minimize
  bring: "\uf090",        // nf-fa-sign_in
  close: "\uf00d",        // nf-fa-times
  closeAll: "\uf057",     // nf-fa-times_circle
  reveal: "\uf07b",       // nf-fa-folder
  pin: "\uf08d",          // nf-fa-thumb_tack
  remove: "\uf056",       // nf-fa-minus_circle
  move: "\uf047",         // nf-fa-arrows
  hide: "\uf070",         // nf-fa-eye_slash
  settings: "\uf013",     // nf-fa-cog
  apps: "\uf00a",         // nf-fa-th
  theme: "\uf1fc",        // nf-fa-paintbrush
  image: "\uf03e",        // nf-fa-image
  behavior: "\uf1de",     // nf-fa-sliders
  workspaces: "\uf009",   // nf-fa-th_large
  about: "\uf05a"         // nf-fa-info_circle
}

function glyph(name) { return GLYPHS[name] || "" }
