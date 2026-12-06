// kpgx01 (KNUP KP-GX01, Allwinner A33, fbdev) - derived from rg35xx
#include <stdio.h>
#include <stdlib.h>
#include <stdbool.h>
#include <linux/fb.h>
#include <sys/ioctl.h>
#include <sys/mman.h>

#include <fcntl.h>
#include <unistd.h>
#include <errno.h>

#include <msettings.h>

#include "defines.h"
#include "platform.h"
#include "api.h"
#include "utils.h"
#include <time.h>

#include <dirent.h>
#include <string.h>
#ifndef FBIO_WAITFORVSYNC
#define FBIO_WAITFORVSYNC _IOW('F', 0x20, __u32)
#endif
static int vsync_ok = 1; // set to 0 if FBIO_WAITFORVSYNC is not supported
static int fb_bgr = 0;   // 1 if framebuffer is ABGR (red at offset 0)
static int fb_pages = 2; // 1 if driver refuses double buffering
static void wait_vsync(void);


///////////////////////////////
// sunxi-joypad (uinput, created by /usr/bin/sunxi-joypad)
#define RAW_UP			544
#define RAW_DOWN		545
#define RAW_LEFT		546
#define RAW_RIGHT		547
#define RAW_A			304
#define RAW_B			305
#define RAW_X			307
#define RAW_Y			308
#define RAW_L1			310
#define RAW_R1			311
#define RAW_L2			312
#define RAW_R2			313
#define RAW_SELECT		314
#define RAW_START		315
#define RAW_MENU		704 // FN (BTN_TRIGGER_HAPPY1, confirmed on device)
#define RAW_L3			317
#define RAW_R3			318
// axp22-supplyer / gpio-keys-polled
#define RAW_POWER		116
#define RAW_PLUS		115
#define RAW_MINUS		114

#define INPUT_COUNT 4
static int inputs[INPUT_COUNT] = {-1,-1,-1,-1};
static const char* input_names[INPUT_COUNT] = {"sunxi-joypad","axp22-supplyer","gpio-keys-polled","sunxi-keyboard"};
#define KP_EVIOCGNAME(len) _IOC(_IOC_READ, 'E', 0x06, len)

static int open_input_by_name(const char* want) {
	char path[32], name[128];
	for (int n=0; n<32; n++) {
		sprintf(path, "/dev/input/event%d", n);
		int fd = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC);
		if (fd<0) continue;
		memset(name,0,sizeof(name));
		if (ioctl(fd, KP_EVIOCGNAME(sizeof(name)-1), name)>=0 && !strcmp(name,want)) {
			LOG_info("input %s -> %s\n", want, path);
			return fd;
		}
		close(fd);
	}
	LOG_info("input %s not found\n", want);
	return -1;
}

// analog sticks on sunxi-joypad: ABS 0/1 = left stick, ABS 3/4 = right stick
struct kp_absinfo { int32_t value, minimum, maximum, fuzz, flat, resolution; };
#define KP_EVIOCGABS(abs) _IOC(_IOC_READ, 'E', 0x40 + (abs), sizeof(struct kp_absinfo))
static int abs_min[8], abs_max[8];

void PLAT_initInput(void) {
	for (int i=0; i<INPUT_COUNT; i++) inputs[i] = open_input_by_name(input_names[i]);
	for (int a=0; a<8; a++) { abs_min[a] = -32768; abs_max[a] = 32767; }
	if (inputs[0]>=0) {
		int axes[6] = {0,1,2,3,4,5};
		for (int k=0; k<6; k++) {
			struct kp_absinfo ai;
			if (ioctl(inputs[0], KP_EVIOCGABS(axes[k]), &ai)==0 && ai.maximum>ai.minimum) {
				abs_min[axes[k]] = ai.minimum; abs_max[axes[k]] = ai.maximum;
			}
			LOG_info("abs %d: %d..%d\n", axes[k], abs_min[axes[k]], abs_max[axes[k]]);
		}
	}
	pad.map_leftstick_to_dpad = 1;
}

static int axis_value(int code, int value) { // -> -0x7fff..0x7fff
	long lo = abs_min[code], hi = abs_max[code];
	long v = (value - lo) * 0xfffeL / (hi - lo) - 0x7fff;
	if (v < -0x7fff) v = -0x7fff; if (v > 0x7fff) v = 0x7fff;
	return (int)v;
}

static void apply_btn(int btn, int id, int pressed, uint32_t tick) {
	if (!pressed) {
		if (pad.is_pressed & btn) {
			if ((tick - pad.begin_time[id]) > (PAD_REPEAT_DELAY + PAD_REPEAT_INTERVAL)) {
				pad.just_released	|= btn; // set
			} else {
				pad.just_released_short	|= btn; // set
			}
		}
		pad.is_pressed		&= ~btn; // unset
		pad.just_repeated	&= ~btn; // unset
		pad.begin_time[id] = 0;
	}
	else if ((pad.is_pressed & btn)==BTN_NONE) {
		pad.just_pressed	|= btn; // set
		pad.is_pressed		|= btn; // set
		pad.begin_time[id]  = tick;
		pad.repeat_at[id]	= tick + PAD_REPEAT_DELAY;
	}
}

// Select+Start pressed together acts as MENU (FN still unconfirmed)
static int held_select = 0, held_start = 0, chord_menu = 0;
void PLAT_quitInput(void) {
	for (int i=0; i<INPUT_COUNT; i++) {
		if (inputs[i]>=0) close(inputs[i]);
	}
}

// from <linux/input.h> which has BTN_ constants that conflict with platform.h
// NOTE: the KP-GX01 kernel (3.4, 32-bit) sends 16-byte events with a 32-bit
// timeval. Our toolchain defaults to 64-bit time_t, so use fixed-width fields.
struct input_event {
	uint32_t time_sec;
	uint32_t time_usec;
	__u16 type;
	__u16 code;
	__s32 value;
};
#define EV_KEY			0x01
#define EV_ABS			0x03

void PLAT_pollInput(void) {
		// reset transient state
	pad.just_pressed = BTN_NONE;
	pad.just_released = BTN_NONE;
	pad.just_released_short = BTN_NONE;
	pad.just_repeated = BTN_NONE;

	uint32_t tick = SDL_GetTicks();
	for (int i=0; i<BTN_ID_COUNT; i++) {
		int _btn = 1 << i;
		if ((pad.is_pressed & _btn) && (tick>=pad.repeat_at[i])) {
			pad.just_repeated |= _btn; // set
			pad.repeat_at[i] += PAD_REPEAT_INTERVAL;
		}
	}
	
	// the actual poll
	int input;
	static struct input_event event;
	for (int i=0; i<INPUT_COUNT; i++) {
		input = inputs[i];
		if (input<0) continue;
		while (read(input, &event, sizeof(event))==sizeof(event)) {
			if (event.type!=EV_KEY && event.type!=EV_ABS) continue;

			int btn = BTN_NONE;
			int pressed = 0; // 0=up,1=down
			int id = -1;
			int type = event.type;
			int code = event.code;
			int value = event.value;
			
			// TODO: tmp, hardcoded, missing some buttons
			if (type==EV_KEY) {
				if (value>1) continue; // ignore repeats
			
				pressed = value;
				{ static int logged = 0; if (logged<300) { logged++; LOG_info("key %i (%i) from %s\n", code, pressed, input_names[i]); } }
				     if (code==RAW_UP) 		{ btn = BTN_DPAD_UP; 	id = BTN_ID_DPAD_UP; }
	 			else if (code==RAW_DOWN)	{ btn = BTN_DPAD_DOWN; 	id = BTN_ID_DPAD_DOWN; }
				else if (code==RAW_LEFT)	{ btn = BTN_DPAD_LEFT; 	id = BTN_ID_DPAD_LEFT; }
				else if (code==RAW_RIGHT)	{ btn = BTN_DPAD_RIGHT; id = BTN_ID_DPAD_RIGHT; }
				else if (code==RAW_A)		{ btn = BTN_A; 			id = BTN_ID_A; }
				else if (code==RAW_B)		{ btn = BTN_B; 			id = BTN_ID_B; }
				else if (code==RAW_X)		{ btn = BTN_X; 			id = BTN_ID_X; }
				else if (code==RAW_Y)		{ btn = BTN_Y; 			id = BTN_ID_Y; }
				else if (code==RAW_START)	{ btn = BTN_START; 		id = BTN_ID_START; }
				else if (code==RAW_SELECT)	{ btn = BTN_SELECT; 	id = BTN_ID_SELECT; }
				else if (code==RAW_MENU)	{ btn = BTN_MENU; 		id = BTN_ID_MENU; }
				else if (code==RAW_L1)		{ btn = BTN_L1; 		id = BTN_ID_L1; }
				else if (code==RAW_L2)		{ btn = BTN_L2; 		id = BTN_ID_L2; }
				else if (code==RAW_R1)		{ btn = BTN_R1; 		id = BTN_ID_R1; }
				else if (code==RAW_R2)		{ btn = BTN_R2; 		id = BTN_ID_R2; }
				else if (code==RAW_L3)		{ btn = BTN_L3; 		id = BTN_ID_L3; }
				else if (code==RAW_R3)		{ btn = BTN_R3; 		id = BTN_ID_R3; }
				else if (code==RAW_POWER)	{ btn = BTN_POWER; 		id = BTN_ID_POWER; }
				else if (code==RAW_PLUS)	{ btn = BTN_PLUS; 		id = BTN_ID_PLUS; }
				else if (code==RAW_MINUS)	{ btn = BTN_MINUS; 		id = BTN_ID_MINUS; }
				else LOG_info("unmapped key: %i (%i) dev %i\n", code, pressed, i);

				if (code==RAW_SELECT) held_select = pressed;
				if (code==RAW_START)  held_start  = pressed;
				if (held_select && held_start && !chord_menu) {
					chord_menu = 1;
					apply_btn(BTN_SELECT, BTN_ID_SELECT, 0, tick);
					apply_btn(BTN_START,  BTN_ID_START,  0, tick);
					apply_btn(BTN_MENU,   BTN_ID_MENU,   1, tick);
					continue;
				}
				if (chord_menu) {
					if (!held_select && !held_start) {
						chord_menu = 0;
						apply_btn(BTN_MENU, BTN_ID_MENU, 0, tick);
					}
					if (code==RAW_SELECT || code==RAW_START) continue;
				}
			}
			else if (type==EV_ABS && i==0) {
				if (code==0) {
					pad.laxis.x = axis_value(code, value);
					if (pad.map_leftstick_to_dpad) PAD_setAnalog(BTN_ID_DPAD_LEFT, BTN_ID_DPAD_RIGHT, pad.laxis.x, tick+PAD_REPEAT_DELAY);
				}
				else if (code==1) {
					pad.laxis.y = axis_value(code, value);
					if (pad.map_leftstick_to_dpad) PAD_setAnalog(BTN_ID_DPAD_UP, BTN_ID_DPAD_DOWN, pad.laxis.y, tick+PAD_REPEAT_DELAY);
				}
				// right stick: ABS_RX/ABS_RY (3/4) or ABS_Z/ABS_RZ (2/5), depending on the driver
				else if (code==3 || code==2) pad.raxis.x = axis_value(code, value);
				else if (code==4 || code==5) pad.raxis.y = axis_value(code, value);
				if (code<16) {
					static int seen_abs = 0;
					if (!(seen_abs & (1<<code))) { seen_abs |= 1<<code; LOG_info("abs event: code %i value %i\n", code, value); }
				}
				continue;
			}
			
			if (btn==BTN_NONE) continue;
			apply_btn(btn, id, pressed, tick);
		}
	}

	// Vol+/- change the volume; with Select held they change the brightness
	int up = (pad.just_pressed|pad.just_repeated) & BTN_PLUS;
	int down = (pad.just_pressed|pad.just_repeated) & BTN_MINUS;
	if (up || down) {
		if (pad.is_pressed & BTN_SELECT) {
			int v = GetBrightness() + (up?1:-1);
			if (v>=0 && v<=BRIGHTNESS_MAX) SetBrightness(v);
		} else {
			int v = GetVolume() + (up?1:-1);
			if (v>=0 && v<=VOLUME_MAX) SetVolume(v);
		}
	}
}
int PLAT_shouldWake(void) {
	int input;
	static struct input_event event;
	for (int i=0; i<INPUT_COUNT; i++) {
		input = inputs[i];
		if (input<0) continue;
		while (read(input, &event, sizeof(event))==sizeof(event)) {
			if (event.type==EV_KEY && event.code==RAW_POWER && event.value==0) {
				return 1;
			}
		}
	}
	return 0;
}

static struct VID_Context {
	int fdfb; // /dev/fb0 handler
	struct fb_fix_screeninfo finfo;  //fixed fb info
	struct fb_var_screeninfo vinfo;  //adjustable fb info
	void *fbmmap; //mmap address of the framebuffer
	SDL_Surface* screen;  //swsurface to let sdl thinking it's the screen
	SDL_Surface* screen2;  //used to apply screen_effect
	SDL_Surface* screengame;  //used to apply screen_effect
	int linewidth;
	int screen_size;
	int width;  //current width 
	int height; // current height
	int pitch;  //sdl bpp
	int rotate;
	int rotategame;
	int page;
	int numpages;
	uint32_t offset;
	uint64_t vsync_refresh;
	SDL_Rect targetRect;
	int renderingGame;
} vid;


void pan_display(int page){
	if (fb_pages<2) page = 0;
	vid.vinfo.yoffset = vid.vinfo.yres * page;
	ioctl(vid.fdfb, FBIOPAN_DISPLAY, &vid.vinfo);
}

uint64_t measureAverageVsyncNs(void) {
    struct timespec start_time, end_time;
    uint32_t res = 0;
    const int target_iterations = 20;

	wait_vsync();
    // 🎯 Step 1: Capture the baseline high-resolution absolute monotonic timestamp
    if (clock_gettime(CLOCK_MONOTONIC, &start_time) != 0) {
        return 0; // Kernel clock subsystem error fallback
    }

    // 🎯 Step 2: Loop exactly 20 times directly hitting the kernel ioctl layer
    for (int i = 0; i < target_iterations; i++) {
        /* 
         * This ioctl call yields the thread context directly to the Allwinner hardware IRQ handler, 
         * blocking execution cleanly until the LCD panel raster beam returns to line zero.
         */
        wait_vsync();
    }

    // 🎯 Step 3: Capture the terminal high-resolution absolute timestamp
    if (clock_gettime(CLOCK_MONOTONIC, &end_time) != 0) {
        return 0; 
    }

    // 🎯 Step 4: Calculate total elapsed delta time converted completely to nanoseconds
    uint64_t total_elapsed_ns = (uint64_t)(end_time.tv_sec - start_time.tv_sec) * 1000000000ULL;
    
    if (end_time.tv_nsec >= start_time.tv_nsec) {
        total_elapsed_ns += (uint64_t)(end_time.tv_nsec - start_time.tv_nsec);
    } else {
        total_elapsed_ns -= (uint64_t)(start_time.tv_nsec - end_time.tv_nsec);
    }

    // 🎯 Step 5: Extract the exact arithmetic mean duration per interval step pass
    uint64_t average_vsync_ns = total_elapsed_ns / (uint64_t)target_iterations;

    return average_vsync_ns;
}

void get_fbinfo(void){
    ioctl(vid.fdfb, FBIOGET_FSCREENINFO, &vid.finfo);
    ioctl(vid.fdfb, FBIOGET_VSCREENINFO, &vid.vinfo);
	
    fprintf(stdout, "Fixed screen informations\n"
		"-------------------------\n"
		"Id string: %s\n"
		"FB start memory: %p\n"
		"FB memory size: %d\n"
		"FB LineLength: %d\n"
		"FB mmio_start: %p\n"
		"FB mmio_len: %d\n",
		vid.finfo.id, (void *)vid.finfo.smem_start, vid.finfo.smem_len,vid.finfo.line_length, (void *)vid.finfo.mmio_start, vid.finfo.mmio_len);

	fprintf(stdout, "Variable screen informations\n"
		"----------------------------\n"
		"xres: %d\n"
		"yres: %d\n"
		"xres_virtual: %d\n"
		"yres_virtual: %d\n"
		"bits_per_pixel: %d\n\n"
		"RED: L=%d, O=%d\n"
		"GREEN: L=%d, O=%d\n"
		"BLUE: L=%d, O=%d\n"            
		"ALPHA: L=%d, O=%d\n\n"

		"width: %d\n"
		"height: %d\n"
		"pixclock: %d\n"
		"left_margin: %d\n"
		"right_margin: %d\n"
		"upper_margin: %d\n"
		"lower_margin: %d\n"
		"hsync_len: %d\n"
		"vsync_len: %d\n"
		"sync: %d\n"
		"vmode: %d\n"
		"rotate: %d\n"
		"colorspace: %d\n",
		vid.vinfo.xres, vid.vinfo.yres, vid.vinfo.xres_virtual,
		vid.vinfo.yres_virtual, vid.vinfo.bits_per_pixel,
		vid.vinfo.red.length, vid.vinfo.red.offset,
		vid.vinfo.blue.length,vid.vinfo.blue.offset,
		vid.vinfo.green.length,vid.vinfo.green.offset,
		vid.vinfo.transp.length,vid.vinfo.transp.offset,
		vid.vinfo.width, vid.vinfo.height,
		vid.vinfo.pixclock,
		vid.vinfo.left_margin, vid.vinfo.right_margin,
		vid.vinfo.upper_margin, vid.vinfo.lower_margin,
		vid.vinfo.hsync_len, vid.vinfo.vsync_len
		,vid.vinfo.sync, vid.vinfo.vmode, vid.vinfo.rotate, vid.vinfo.colorspace
	);

    //fprintf(stdout, "PixelFormat is %d\n", vinfo.pixelformat);
    fflush(stdout);
}

void set_fbinfo(void){

	int i = ioctl(vid.fdfb, FBIOPUT_VSCREENINFO, &vid.vinfo);
	if (i<0) {
		fprintf(stdout, "FBIOPUT_VSCREENINFO failed with error %s\n", strerror(errno));
	}
}


void SetHDMI(int value) { (void)value; } // no HDMI on KP-GX01

static void wait_vsync(void) {
	static uint64_t last = 0;
	if (vsync_ok) {
		uint32_t arg = 0;
		if (ioctl(vid.fdfb, FBIO_WAITFORVSYNC, &arg)==0) return;
		LOG_info("FBIO_WAITFORVSYNC unsupported, using timer\n");
		vsync_ok = 0;
	}
	struct timespec ts; clock_gettime(CLOCK_MONOTONIC, &ts);
	uint64_t now = (uint64_t)ts.tv_sec*1000000000ULL + ts.tv_nsec;
	uint64_t frame = 16666667ULL;
	uint64_t next = last + frame;
	if (last && now < next) { usleep((next-now)/1000); last = next; }
	else last = now;
}

int cpufreq_menu,cpufreq_game,cpufreq_perf,cpufreq_powersave,cpufreq_max,cpufreq_sleep;
static SDL_Surface * screengame_16;
static SDL_Surface * screengame_32;

SDL_Surface* PLAT_initVideo(void) {

	//set default cpu frequencies only if defined, useful for cases where the initvideo is reqquested out of the system.
	if (getenv("CPU_SPEED_MENU") != NULL && getenv("CPU_SPEED_POWERSAVE") != NULL && getenv("CPU_SPEED_GAME") != NULL && getenv("CPU_SPEED_PERF") != NULL && getenv("CPU_SPEED_MAX") != NULL) {
	//looks for environment cpu frequencies
		cpufreq_menu = atoi(getenv("CPU_SPEED_MENU"));
		LOG_info("CPU_SPEED_MENU = %d\n", cpufreq_menu);
		cpufreq_powersave= atoi(getenv("CPU_SPEED_POWERSAVE"));
		LOG_info("CPU_SPEED_POWERSAVE = %d\n", cpufreq_powersave);
		cpufreq_game = atoi(getenv("CPU_SPEED_GAME"));	
		LOG_info("CPU_SPEED_GAME = %d\n", cpufreq_game);
		cpufreq_perf = atoi(getenv("CPU_SPEED_PERF"));
		LOG_info("CPU_SPEED_PERF = %d\n", cpufreq_perf);
		cpufreq_max = atoi(getenv("CPU_SPEED_MAX"));
		LOG_info("CPU_SPEED_MAX = %d\n", cpufreq_max);
		cpufreq_sleep = atoi(getenv("CPU_SPEED_SLEEP"));
		LOG_info("CPU_SPEED_SLEEP = %d\n", cpufreq_sleep);
	} 

	int w,p,h,hz = 0;
	{
		vid.fdfb = open("/dev/fb0", O_RDWR);
		w = FIXED_WIDTH;
		h = FIXED_HEIGHT;
		p = FIXED_PITCH;
	}

	DEVICE_WIDTH = w;
	DEVICE_HEIGHT = h;
	DEVICE_PITCH = p;
	vid.rotate = 0;
	vid.rotategame = vid.rotate;
	get_fbinfo();	

	if (exists(ROTATE_SYSTEM_PATH)) {
		vid.rotate = getInt(ROTATE_SYSTEM_PATH) &3;
	}
	GAME_WIDTH = DEVICE_WIDTH;
	GAME_HEIGHT = DEVICE_HEIGHT;
	if (vid.rotate % 2 == 1) {
		DEVICE_WIDTH = h;
		DEVICE_HEIGHT = w;
		vid.rotategame = (4-vid.rotate)&3;
	}
	

    vid.vinfo.xres=w;
    vid.vinfo.yres=h;
	vid.vinfo.xres_virtual = vid.vinfo.xres;
	vid.vinfo.yres_virtual = vid.vinfo.yres * 2;
	vid.vinfo.bits_per_pixel=32;
	//at the beginning set the screen size to 640x480
    set_fbinfo();
	get_fbinfo();
	if (vid.vinfo.bits_per_pixel!=32 || vid.vinfo.yres_virtual < vid.vinfo.yres*2) {
		LOG_info("double buffer refused (bpp=%d yv=%d), retrying single page\n", vid.vinfo.bits_per_pixel, vid.vinfo.yres_virtual);
		vid.vinfo.yres_virtual = vid.vinfo.yres;
		vid.vinfo.bits_per_pixel = 32;
		set_fbinfo();
		get_fbinfo();
		fb_pages = (vid.vinfo.yres_virtual >= vid.vinfo.yres*2) ? 2 : 1;
	}
	fb_bgr = (vid.vinfo.red.offset==0);
	LOG_info("fb: %s, pages=%d\n", fb_bgr?"ABGR":"ARGB", fb_pages);
	LOG_info("DEVICE_WIDTH=%d, DEVICE_HEIGHT=%d, DEVICE_PITCH=%d Virtual %dx%d\n", DEVICE_WIDTH, DEVICE_HEIGHT, DEVICE_PITCH, vid.vinfo.xres_virtual, vid.vinfo.yres_virtual);fflush(stdout);
	FIXED_SCALE = _FIXED_SCALE;
	InitAssetRects();
	vid.vsync_refresh = 16666700; //virtual 60Hz
	if (is_minarch!=0){
		vid.vsync_refresh=measureAverageVsyncNs(); //calibration of virtual vsync after hdmi/lcd out selected
		// sunxi fb returns from FBIO_WAITFORVSYNC without waiting: fall back to a 60 Hz timer
		if (vid.vsync_refresh < 5000000ULL || vid.vsync_refresh > 40000000ULL) {
			LOG_info("vsync ioctl does not block (%llu ns), using 60 Hz timer\n", (unsigned long long)vid.vsync_refresh);
			vsync_ok = 0;
			vid.vsync_refresh = 16666667ULL;
		}
	} 
	vid.vinfo.xoffset=0;
	vid.vinfo.yoffset=0;
	vid.page = 0;
	pan_display(vid.page);

	vid.offset = (fb_pages>1) ? vid.vinfo.yres * vid.finfo.line_length : 0;
	vid.screen_size = vid.vinfo.yres * vid.finfo.line_length * fb_pages;
	vid.linewidth = vid.finfo.line_length/(vid.vinfo.bits_per_pixel/8);

	vid.screen =  SDL_CreateRGBSurface(0, DEVICE_WIDTH, DEVICE_HEIGHT, FIXED_DEPTH, RGBA_MASK_565);
	vid.screen2 = SDL_CreateRGBSurface(0, GAME_WIDTH, GAME_HEIGHT, FIXED_DEPTH, RGBA_MASK_565); 
	screengame_16 = SDL_CreateRGBSurface(0, GAME_WIDTH, GAME_HEIGHT, FIXED_DEPTH, RGBA_MASK_565);
	screengame_32 = SDL_CreateRGBSurface(0, GAME_WIDTH, GAME_HEIGHT, FIXED_DEPTH*2,RGBA_MASK_8888);
	PLAT_getScreenGame();
	//create a mmap with the maximum available memory, we avoid recreating it during the resize as it is useless and waste of time.
    vid.fbmmap = mmap(NULL, vid.screen_size, PROT_READ | PROT_WRITE, MAP_SHARED, vid.fdfb, 0);
	vid.renderingGame = 0;
	
	return vid.screen;
}

void PLAT_quitVideo(void) {
	if (vid.screen) SDL_FreeSurface(vid.screen);
	if (vid.screen2) SDL_FreeSurface(vid.screen2);
    if (screengame_16) SDL_FreeSurface(screengame_16);
    if (screengame_32) SDL_FreeSurface(screengame_32);
	munmap(vid.fbmmap, 0);	
    close(vid.fdfb);
}

void PLAT_clearVideo(SDL_Surface* screen) {
	SDL_FillRect(vid.screen, NULL, 0); // TODO: revisit
	SDL_FillRect(vid.screen2, NULL, 0);
	SDL_FillRect(screengame_16, NULL, 0);
	SDL_FillRect(screengame_32, NULL, 0);
}

void PLAT_clearAll(void) {
	SDL_FillRect(vid.screen, NULL, 0); // TODO: revisit
	SDL_FillRect(vid.screen2, NULL, 0);
	SDL_FillRect(screengame_16, NULL, 0);
	SDL_FillRect(screengame_32, NULL, 0);
	memset(vid.fbmmap, 0, vid.screen_size);
}

void PLAT_setVsync(int vsync) {
	// buh
}

//static int hard_scale = 4; // TODO: base src size, eg. 160x144 can be 4
static void resizeVideo(int w, int h, int p, int game) {
	// buh
}

static int next_effect = EFFECT_NONE;
static int effect_type = EFFECT_NONE;

SDL_Surface* PLAT_resizeVideo(int w, int h, int p) {
//	resizeVideo(w,h,p,0);
	return vid.screen;
}

void PLAT_setVideoScaleClip(int x, int y, int width, int height) {
	// buh
}
void PLAT_setNearestNeighbor(int enabled) {
	// buh
}

void PLAT_setEffect(int effect) {
	next_effect = effect;
}

void PLAT_vsync(int remaining) {
	if (remaining > 0) {
		usleep(remaining*1000);
	} else {
		int res = 0;
		wait_vsync();
	}
}

//uint32_t src_w, src_h;
//struct timespec start_time, mid_time, end_time;
int quick = 0;
void PLAT_blitRenderer(GFX_Renderer* renderer) {
//	src_w=renderer->src_surface->w;
//    src_h=renderer->src_surface->h;
//   clock_gettime(CLOCK_MONOTONIC, &start_time);
	if (effect_type!=next_effect) {
		effect_type = next_effect;
	}

	if (effect_type==EFFECT_LINE) {
		scale_mat_nearest_lut_rgb565_neon_fast_xy_pitch(renderer->src_surface->pixels, renderer->src_surface->w, renderer->src_surface->h, renderer->src_surface->pitch, vid.screen2->pixels, vid.screen2->w, vid.screen2->h, vid.screen2->pitch, renderer->dst_x, renderer->dst_y,renderer->dst_w, renderer->dst_h);
		scale1x_line(vid.screen2->pixels, vid.screengame->pixels, vid.screen2->w, vid.screen2->h, vid.screen2->pitch, vid.screengame->w, vid.screengame->h, vid.screengame->pitch);
	}
	else if (effect_type==EFFECT_GRID) {
		scale_mat_nearest_lut_rgb565_neon_fast_xy_pitch(renderer->src_surface->pixels, renderer->src_surface->w, renderer->src_surface->h, renderer->src_surface->pitch, vid.screen2->pixels, vid.screen2->w, vid.screen2->h, vid.screen2->pitch, renderer->dst_x, renderer->dst_y,renderer->dst_w, renderer->dst_h);
		scale1x_grid(vid.screen2->pixels, vid.screengame->pixels, vid.screen2->w, vid.screen2->h, vid.screen2->pitch, vid.screengame->w, vid.screengame->h, vid.screengame->pitch);
	}
	else {
	//	scale_mat_nearest_lut_rgb565_neon_fast_xy_pitch(renderer->src_surface->pixels, renderer->src_surface->w, renderer->src_surface->h, renderer->src_surface->pitch, vid.screengame->pixels, vid.screengame->w, vid.screengame->h, vid.screengame->pitch, renderer->dst_x, renderer->dst_y,renderer->dst_w, renderer->dst_h);
		//SDL_SoftStretch(renderer->src_surface, NULL, vid.screen, &(SDL_Rect){renderer->dst_x,renderer->dst_y,renderer->dst_w,renderer->dst_h});
		if (GFX_getRealScaler() == SCALER_NEAREST) {
			scale_mat_nearest_lut_rgb565_neon_fast_xy_pitch(renderer->src_surface->pixels, renderer->src_surface->w, renderer->src_surface->h, renderer->src_surface->pitch, vid.screengame->pixels, vid.screengame->w, vid.screengame->h, vid.screengame->pitch, renderer->dst_x, renderer->dst_y,renderer->dst_w, renderer->dst_h);
		} else {
			vid.page ^= !show_debug;
			uint32_t * target = vid.fbmmap+vid.page*vid.offset;
			quick = 1;
			if (show_debug) {
				target = vid.screengame->pixels;
				quick = 0;
				scale_mat_sharp_bilinear_565_to_8888_neon(
					(const uint16_t*)renderer->src_surface->pixels, 
					renderer->src_surface->w, 
					renderer->src_surface->h, 
					renderer->src_surface->pitch,
					target, // Destinazione finale a 32-bit
					vid.screengame->w, 
					vid.screengame->h, 
					vid.screengame->pitch, // NOTA: Il pitch di destinazione raddoppia perché ARGB8888 usa 4 byte per pixel
					renderer->dst_x, 
					renderer->dst_y,
					renderer->dst_w, 
					renderer->dst_h
				);
			} else {
				(fb_bgr?scale_mat_sharp_bilinear_565_to_8888_neon_abgr:scale_mat_sharp_bilinear_565_to_8888_neon)(
					(const uint16_t*)renderer->src_surface->pixels, 
					renderer->src_surface->w, 
					renderer->src_surface->h, 
					renderer->src_surface->pitch,
					target, // Destinazione finale a 32-bit
					vid.screengame->w, 
					vid.screengame->h, 
					vid.screengame->pitch, // NOTA: Il pitch di destinazione raddoppia perché ARGB8888 usa 4 byte per pixel
					renderer->dst_x, 
					renderer->dst_y,
					renderer->dst_w, 
					renderer->dst_h
				);
			}
		}
	
	}
	vid.targetRect.x = renderer->dst_x;
	vid.targetRect.y = renderer->dst_y;
	vid.targetRect.w = renderer->dst_w;
	vid.targetRect.h = renderer->dst_h;
	vid.renderingGame = 1;
}
	void PLAT_pan(void) {

	}
void PLAT_flip(SDL_Surface* IGNORED, int sync) { //this rotates minarch menu + minui + tools
//	uint32_t now = SDL_GetTicks();
	vid.page ^= !quick;
	if (!vid.renderingGame) {
		vid.targetRect.x = 0;
		vid.targetRect.y = 0;
		vid.targetRect.w = vid.screen->w;
		vid.targetRect.h = vid.screen->h;
		//vid.page = 0;
		if (vid.rotate == 0)
		{
			// 90 Rotation
			(fb_bgr?FlipRotate000bgr:FlipRotate000)(vid.screen, vid.fbmmap+vid.page*vid.offset,vid.linewidth, vid.targetRect);
		}
		if (vid.rotate == 1)
		{
			// 90 Rotation
			(fb_bgr?FlipRotate090bgr:FlipRotate090)(vid.screen, vid.fbmmap+vid.page*vid.offset,vid.linewidth, vid.targetRect);
		}
		if (vid.rotate == 2)
		{
			// 180 Rotation
			(fb_bgr?FlipRotate180bgr:FlipRotate180)(vid.screen, vid.fbmmap+vid.page*vid.offset,vid.linewidth, vid.targetRect);
		}
		if (vid.rotate == 3)
		{
			// 270 Rotation
			(fb_bgr?FlipRotate270bgr:FlipRotate270)(vid.screen, vid.fbmmap+vid.page*vid.offset,vid.linewidth, vid.targetRect);
		}
		pan_display(vid.page);
	} else {
		// No Rotation
//      clock_gettime(CLOCK_MONOTONIC, &mid_time);
			if ((GFX_getRealScaler() == SCALER_NEAREST)||(effect_type != EFFECT_NONE)){
				(fb_bgr?neon_convert_565_to_8888_abgr:neon_convert_565_to_8888)(vid.screengame->w,vid.screengame->h, vid.fbmmap+vid.page*vid.offset, vid.screengame->w, vid.screengame->pixels, vid.screengame->w);
			} else {
				if (!quick) (fb_bgr?neon_copy_abgr8888:neon_copy_argb8888)(vid.screengame->w, vid.screengame->h, vid.fbmmap+vid.page*vid.offset, vid.screengame->pitch, vid.screengame->pixels, vid.screengame->pitch);
			//	memcpy(vid.fbmmap+vid.page*vid.offset,vid.screengame->pixels,vid.screengame->pitch*vid.screengame->w);
		}
		
	//	clock_gettime(CLOCK_MONOTONIC, &end_time);
	//	uint64_t scaler_elapsed_ns = (uint64_t)(mid_time.tv_sec - start_time.tv_sec) * 1000000000ULL;
	//	uint64_t copy_elapsed_ns = (uint64_t)(end_time.tv_sec - mid_time.tv_sec) * 1000000000ULL;
	//    if (mid_time.tv_nsec >= start_time.tv_nsec) {
	//        scaler_elapsed_ns += (uint64_t)(mid_time.tv_nsec - start_time.tv_nsec);
	//    } else {
	//        scaler_elapsed_ns -= (uint64_t)(start_time.tv_nsec - mid_time.tv_nsec);
	//    }
	//	if (end_time.tv_nsec >= mid_time.tv_nsec) {
	//        copy_elapsed_ns += (uint64_t)(end_time.tv_nsec - mid_time.tv_nsec);
	//    } else {
	//        copy_elapsed_ns -= (uint64_t)(mid_time.tv_nsec - end_time.tv_nsec);
	//    }
	//	LOG_info("Scaler %s took %llu usec + %llu usec %dx%d->%dx%d\n",current_scaler ? "Sharp":"Near",scaler_elapsed_ns/1000, copy_elapsed_ns/1000, src_w,src_h,vid.screengame->w,vid.screengame->h);

		vid.renderingGame = 0;
		quick = 0;
		if (sync) {
			PLAT_vsync(0);
		}
		pan_display(vid.page);
	}	
//	LOG_info("FLIP_VIDEO took %imsec\n", SDL_GetTicks()-now);fflush(stdout);
}

///////////////////////////////

#define OVERLAY_WIDTH PILL_SIZE // unscaled
#define OVERLAY_HEIGHT PILL_SIZE // unscaled
#define OVERLAY_BPP 4
#define OVERLAY_DEPTH 16
#define OVERLAY_PITCH (OVERLAY_WIDTH * OVERLAY_BPP) // unscaled
#define OVERLAY_RGBA_MASK 0x00ff0000,0x0000ff00,0x000000ff,0xff000000 // ARGB
static struct OVL_Context {
	SDL_Surface* overlay;
} ovl;

SDL_Surface* PLAT_initOverlay(void) {
	// setup surface
	ovl.overlay = SDL_CreateRGBSurface(SDL_SWSURFACE, SCALE1(OVERLAY_WIDTH), SCALE1(OVERLAY_HEIGHT),OVERLAY_DEPTH,OVERLAY_RGBA_MASK);
	return ovl.overlay;
}
void PLAT_quitOverlay(void) {
	if (ovl.overlay) SDL_FreeSurface(ovl.overlay);
}
void PLAT_enableOverlay(int enable) {

}
///////////////////////////////

static int find_sysfs(const char* base, const char* typefile, const char* want, char* out, int outlen) {
	DIR* d = opendir(base); if (!d) return 0;
	struct dirent* e; int found = 0;
	while (!found && (e = readdir(d))) {
		if (e->d_name[0]=='.') continue;
		if (typefile) {
			char p[256], v[64] = {0};
			snprintf(p, sizeof(p), "%s/%s/%s", base, e->d_name, typefile);
			FILE* f = fopen(p, "r"); if (!f) continue;
			if (fgets(v, sizeof(v), f)) v[strcspn(v,"\n")] = 0;
			fclose(f);
			if (strcmp(v, want)) continue;
		}
		snprintf(out, outlen, "%s/%s", base, e->d_name); found = 1;
	}
	closedir(d);
	return found;
}

void PLAT_getBatteryStatus(int* is_charging, int* charge) {
	static char bat[192] = {0};
	if (!bat[0] && !find_sysfs("/sys/class/power_supply", "type", "Battery", bat, sizeof(bat))) {
		*is_charging = 0; *charge = 100; return;
	}
	char p[256], v[32] = {0};
	snprintf(p, sizeof(p), "%s/status", bat);
	getFile(p, v, sizeof(v));
	*is_charging = !strncmp(v, "Charging", 8) || !strncmp(v, "Full", 4);

	snprintf(p, sizeof(p), "%s/capacity", bat);
	int i = exists(p) ? getInt(p) : 100;
	// worry less about battery and more about the game you're playing
	     if (i>80) *charge = 100;
	else if (i>60) *charge =  80;
	else if (i>40) *charge =  60;
	else if (i>20) *charge =  40;
	else if (i>10) *charge =  20;
	else           *charge =  10;
}

void PLAT_enableBacklight(int enable) {
	static char bl[192] = {0};
	if (!bl[0] && !find_sysfs("/sys/class/backlight", NULL, NULL, bl, sizeof(bl))) return;
	char p[256]; snprintf(p, sizeof(p), "%s/bl_power", bl);
	putInt(p, enable ? FB_BLANK_UNBLANK : FB_BLANK_POWERDOWN);
}
// Shows the "Desligando..." screen (same style as the boot screen) on every
// framebuffer page, so it stays up whatever page is being displayed.
static void show_poweroff_screen(void) {
	char path[256];
	const char* sd = getenv("SDCARD_PATH");
	snprintf(path, sizeof(path), "%s/.system/res/desligando%s.argb", sd ? sd : "/mnt/sdcard", LANG_isPT() ? "" : "-en");
	FILE* f = fopen(path, "rb");
	if (!f || !vid.fbmmap) { if (f) fclose(f); return; }
	int page_size = vid.vinfo.yres * vid.finfo.line_length;
	int n = fread(vid.fbmmap, 1, page_size, f);
	fclose(f);
	if (n!=page_size) return;
	if (fb_pages>1) memcpy((uint8_t*)vid.fbmmap + page_size, vid.fbmmap, page_size);
}

void PLAT_powerOff(void) {
	// MinUI must not come back: stop the launch loop (launch.sh) and the
	// boot script (kpgx01-boot.sh), then keep this process alive until the
	// system kills it, so the menu is not redrawn while powering off
	unlink("/tmp/minui_exec");
	close(open("/tmp/kpgx01-poweroff", O_WRONLY|O_CREAT, 0644));
	show_poweroff_screen();
	SND_quit();
	VIB_quit();
	sync();
	system("poweroff");
	for (;;) pause();
}

///////////////////////////////

void PLAT_setCPUSpeed(int speed) {
	// KP-GX01: keep the stock cpufreq governor (soc-policy) for now
	(void)speed;
}

void PLAT_setRumble(int effect, int strength) {
	(void)effect; (void)strength; // no rumble motor
}

int PLAT_pickSampleRate(int requested, int max) {
	return max;
}

char* PLAT_getModel(void) {
	return "KNUP KP-GX01";
}

int PLAT_isOnline(void) {
	return 0;
}

char* PLAT_getIPAddress(void){
	char *outstr = NULL;
	outstr = malloc(8); // Alloca memoria per la stringa
	strcpy(outstr,"Offline");
	return outstr;
}

int PLAT_getNumProcessors(void) {
	//the core can be deactivated by command line
	return sysconf(_SC_NPROCESSORS_ONLN);
}

int PLAT_getProcessorTemp(void) {
	int temp = getInt("/sys/class/thermal/thermal_zone0/temp");
	return temp / 1000;
}

uint32_t PLAT_screenMemSize(void) {

	int fdfb; // /dev/fb0 handler
	struct fb_fix_screeninfo finfo;  //fixed fb info

	fdfb = open("/dev/fb0", O_RDWR);
	ioctl(fdfb, FBIOGET_FSCREENINFO, &finfo);
	close(fdfb);
	return finfo.smem_len;
}

int PLAT_getScreenRotation(int game) {
	if (game) {
		return vid.rotategame;
	} else {
		return vid.rotate;
	}
}

SDL_Surface* PLAT_getScreenGame(void) {
	
	if ((GFX_getRealScaler()==SCALER_NEAREST)||(effect_type!=EFFECT_NONE)) {
		vid.screengame = screengame_16;
	} else {
		vid.screengame = screengame_32;
		(fb_bgr?neon_copy_abgr8888:neon_copy_argb8888)(vid.screengame->w, vid.screengame->h, vid.screengame->pixels , vid.screengame->pitch, vid.fbmmap+vid.page*vid.offset, vid.screengame->pitch);
	}
	return vid.screengame;
}

uint32_t PLAT_getVsyncInterval(void){
	return vid.vsync_refresh;
}

// Real suspend (echo mem > /sys/power/state). The write blocks until the
// console wakes up (Power button). Returns 0 if the kernel refused it.
int PLAT_suspend(void) {
	sync();
	struct timespec t0, t1; clock_gettime(CLOCK_MONOTONIC, &t0);
	int fd = open("/sys/power/state", O_WRONLY);
	if (fd<0) { LOG_info("suspend: cannot open /sys/power/state\n"); return 0; }
	int r = write(fd, "mem", 3);
	int err = errno;
	close(fd);
	clock_gettime(CLOCK_MONOTONIC, &t1);
	if (r!=3) { LOG_info("suspend refused: %s\n", strerror(err)); return 0; }
	LOG_info("resumed from suspend (%ld s)\n", (long)(t1.tv_sec-t0.tv_sec));
	return 1;
}

// Crash reporter: writes the program counter of a crash to the log, so the
// line can be found with addr2line on an unstripped build.
#include <signal.h>
#include <ucontext.h>
static void kp_crash(int sig, siginfo_t* si, void* ctx) {
	ucontext_t* uc = (ucontext_t*)ctx;
	char buf[160];
	int n = snprintf(buf, sizeof(buf), "[CRASH] signal %d addr %p pc %08lx lr %08lx\n", sig, si->si_addr,
		(unsigned long)uc->uc_mcontext.arm_pc, (unsigned long)uc->uc_mcontext.arm_lr);
	write(2, buf, n); write(1, buf, n);
	FILE* f = fopen("/proc/self/maps", "r");
	if (f) { char line[256]; while (fgets(line, sizeof(line), f)) if (strstr(line, "r-xp")) { write(1, line, strlen(line)); } fclose(f); }
	signal(sig, SIG_DFL); raise(sig);
}
__attribute__((constructor)) static void kp_install_crash(void) {
	struct sigaction sa; memset(&sa, 0, sizeof(sa));
	sa.sa_sigaction = kp_crash; sa.sa_flags = SA_SIGINFO;
	sigaction(SIGSEGV, &sa, NULL); sigaction(SIGFPE, &sa, NULL); sigaction(SIGBUS, &sa, NULL);
}
