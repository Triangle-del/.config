/* See LICENSE file for copyright and license details. */
/* Default settings; can be overriden by command line. */
#include "../theme.h"

static int topbar = 1;                      /* -b  option; if 0, dmenu appears at bottom     */
/* -fn option overrides fonts[0]; default X11 font or font set */
static const char *fonts[] = {
	SUCKLESS_FONT_NAME ":size=10"
};
static const char *prompt      = NULL;      /* -p  option; prompt to the left of input field */
static const char *colors[SchemeLast][2] = {
	/*     fg         bg       */
	[SchemeNorm] = { THEME_TEXT, THEME_BASE },
	[SchemeSel] = { THEME_SELECTED_FG, THEME_SELECTED_BG },
	[SchemeOut] = { THEME_GOLD, THEME_BASE },
};
/* -l option; if nonzero, dmenu uses vertical list with given number of lines */
static unsigned int lines      = 0;

/*
 * Characters not considered part of a word while deleting words
 * for example: " /?\"&[]"
 */
static const char worddelimiters[] = " ";
