// kpgx01/platform/platform.h

#ifndef PLATFORM_H
#define PLATFORM_H

///////////////////////////////

#include "sdl.h"

#ifdef __cplusplus
extern "C" {
#endif

SDL_Surface* PLAT_initVideo(void);
void PLAT_initInput(void);
void PLAT_quitInput(void);
void PLAT_pollInput(void);
void PLAT_flip(SDL_Surface* screen, int sync);
void PLAT_quitVideo(void);
void PLAT_clearVideo(SDL_Surface* screen);
void PLAT_clearAll(void);
void PLAT_setVsync(int vsync);
void PLAT_setCPUSpeed(int speed);
int PLAT_getNumProcessors(void);
uint32_t PLAT_screenMemSize(void);
int PLAT_suspend(void); // KP-GX01: 1 if the system really suspended and resumed

#ifdef __cplusplus
}
#endif

#define PAD_poll PLAT_pollInput
#define PAD_wake PLAT_shouldWake
///////////////////////////////

#define	BUTTON_UP		SDLK_KATAKANA
#define	BUTTON_DOWN		SDLK_HIRAGANA
#define	BUTTON_LEFT		SDLK_HENKAN
#define	BUTTON_RIGHT	SDLK_KATAKANAHIRAGANA

#define	BUTTON_SELECT	SDLK_PRINT
#define	BUTTON_START	SDLK_KP_DIVIDE

#define	BUTTON_A		SDLK_MUHENKAN
#define	BUTTON_B		SDLK_KP_JPCOMMA
#define	BUTTON_X		SDLK_KP_ENTER
#define	BUTTON_Y		SDLK_RCTRL

#define	BUTTON_L1		SDLK_RALT
#define	BUTTON_R1		SDLK_BREAK
#define	BUTTON_L2		SDLK_HOME
#define	BUTTON_R2		SDLK_UP
#define BUTTON_L3 		BUTTON_NA
#define BUTTON_R3 		BUTTON_NA

#define	BUTTON_MENU		SDLK_PAGEUP
#define	BUTTON_POWER	SDLK_POWER
#define	BUTTON_PLUS		SDLK_DOWN
#define	BUTTON_MINUS	SDLK_PAGEDOWN

///////////////////////////////

#define CODE_UP		544
#define CODE_DOWN		545
#define CODE_LEFT		547
#define CODE_RIGHT		546

#define CODE_SELECT		314
#define CODE_START		315

#define CODE_A		304
#define CODE_B		305
#define CODE_X		307
#define CODE_Y		308

#define CODE_L1		310
#define CODE_R1		311
#define CODE_L2		312
#define CODE_R2		313
#define CODE_L3		317
#define CODE_R3		318

#define CODE_MENU		704
#define CODE_POWER		116

#define CODE_PLUS		115
#define CODE_MINUS		114

///////////////////////////////

#define JOY_UP			JOY_NA
#define JOY_DOWN		JOY_NA
#define JOY_LEFT		JOY_NA
#define JOY_RIGHT		JOY_NA

#define JOY_SELECT		JOY_NA
#define JOY_START		JOY_NA

#define JOY_A			JOY_NA
#define JOY_B			JOY_NA
#define JOY_X			JOY_NA
#define JOY_Y			JOY_NA

#define JOY_L1			JOY_NA
#define JOY_R1			JOY_NA
#define JOY_L2			JOY_NA
#define JOY_R2			JOY_NA
#define JOY_L3			JOY_NA
#define JOY_R3			JOY_NA

#define JOY_MENU		JOY_NA
#define JOY_POWER		JOY_NA
#define JOY_PLUS		JOY_NA
#define JOY_MINUS		JOY_NA

///////////////////////////////

#define BTN_RESUME			BTN_X
#define BTN_SLEEP 			BTN_POWER
#define BTN_WAKE 			BTN_POWER
#define BTN_MOD_VOLUME 		BTN_NONE
#define BTN_MOD_BRIGHTNESS 	BTN_NONE
#define BTN_MOD_PLUS 		BTN_PLUS
#define BTN_MOD_MINUS 		BTN_MINUS

///////////////////////////////

#define _FIXED_SCALE 	2
#define FIXED_WIDTH		640
#define FIXED_HEIGHT	480
#define HDMI_WIDTH_		1280
#define HDMI_HEIGHT_	720
#define HDMI_HZ_        60
#define FIXED_BPP		2
#define FIXED_DEPTH		(FIXED_BPP * 8)
#define FIXED_PITCH		(FIXED_WIDTH * FIXED_BPP)
#define HDMI_PITCH_		(HDMI_WIDTH_ * FIXED_BPP)
#define FIXED_SIZE		(FIXED_PITCH * FIXED_HEIGHT)
#define HDMI_SIZE_		(HDMI_PITCH_ * HDMI_HEIGHT_)

#define MAX_WIDTH HDMI_WIDTH_
#define MAX_HEIGHT HDMI_WIDTH_
#define MAX_DEPTH 32

///////////////////////////////

#define THISPLATFORM "kpgx01"
#define SDCARD_PATH "/mnt/sdcard"
#define MUTE_VOLUME_RAW 0
#define HAS_NEON
//#define HAS_HDMI

///////////////////////////////

#endif
