#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <fcntl.h>
#include <sys/mman.h>
#include <linux/fb.h>
#include <errno.h>
#include <sys/stat.h>
#include <dlfcn.h>
#include <string.h>

#include "msettings.h"

///////////////////////////////////////

#define SETTINGS_VERSION 3 // 3 = KP-GX01 brightness/volume scale
typedef struct Settings {
	int version; // future proofing
	int brightness;
	int headphones; // available?
	int speaker;
	int jack;
	int hdmi;
	int unused[2]; // for future use
} Settings;
static Settings DefaultSettings = {
	.version = SETTINGS_VERSION,
	.brightness = 7,
	.headphones = 4,
	.speaker = 12,
	.jack = 0,
	.hdmi = 0,
	.unused = {0,0}
};
static Settings *settings;

#define SHM_KEY "/SharedSettings"
static char SettingsPath[256];
static int shm_fd = -1;
static int is_host = 0;
static int shm_size = sizeof(Settings);


void InitSettings(void) {	
	sprintf(SettingsPath, "%s/msettings.bin", getenv("USERDATA_PATH"));
	
	shm_fd = shm_open(SHM_KEY, O_RDWR | O_CREAT | O_EXCL, 0644); // see if it exists
	if (shm_fd==-1 && errno==EEXIST) { // already exists
		puts("Settings client");
		shm_fd = shm_open(SHM_KEY, O_RDWR, 0644);
		settings = mmap(NULL, shm_size, PROT_READ | PROT_WRITE, MAP_SHARED, shm_fd, 0);
	}
	else { // host
		puts("Settings host"); // keymon
		is_host = 1;
		// we created it so set initial size and populate
		ftruncate(shm_fd, shm_size);
		settings = mmap(NULL, shm_size, PROT_READ | PROT_WRITE, MAP_SHARED, shm_fd, 0);
		
		int fd = open(SettingsPath, O_RDONLY);
		if (fd>=0) {
			read(fd, settings, shm_size);
			close(fd);
			if (settings->version!=SETTINGS_VERSION) memcpy(settings, &DefaultSettings, shm_size);
		}
		else {
			// load defaults
			memcpy(settings, &DefaultSettings, shm_size);
		}
		
		// these shouldn't be persisted
		// settings->jack = 0;
	}
	printf("brightness: %i\nspeaker: %i \n", settings->brightness, settings->speaker);
	
	SetVolume(GetVolume());
	SetBrightness(GetBrightness());
}
void QuitSettings(void) {
	munmap(settings, shm_size);
	if (is_host) shm_unlink(SHM_KEY);
}
static inline void SaveSettings(void) {
	int fd = open(SettingsPath, O_CREAT|O_WRONLY, 0644);
	if (fd>=0) {
		write(fd, settings, shm_size);
		close(fd);
		sync();
	}
}

int GetBrightness(void) { // 0-10
	return settings->brightness;
}
void SetBrightness(int value) {
	int raw;
	static const int table[11] = {4, 8, 14, 22, 34, 50, 72, 100, 140, 190, 255};
	if (value<0) value = 0;
	if (value>10) value = 10;
	raw = table[value];
	SetRawBrightness(raw);
	settings->brightness = value;
	SaveSettings();
}

int GetVolume(void) { // 0-20
	return settings->jack ? settings->headphones : settings->speaker;
}
void SetVolume(int value) {
	if (settings->jack) settings->headphones = value;
	else settings->speaker = value;
	
	int raw = value * 2;
	SetRawVolume(raw);
	SaveSettings();
}

// KP-GX01: MinUI drives volume (ALSA "Master" on card 0) and brightness
// (sunxi backlight, 0-255) itself; the stock retro-hotkeys daemon is
// stopped while MinUI runs (see kpgx01-run.sh).
#define BRIGHTNESS_PATH "/sys/class/backlight/sunxi-backlight/brightness"
void SetRawBrightness(int val) { // 0-255
	int fd = open(BRIGHTNESS_PATH, O_WRONLY);
	if (fd>=0) { dprintf(fd, "%d", val); close(fd); }
}
void SetRawVolume(int val) { // 0-40
	char cmd[96];
	snprintf(cmd, sizeof(cmd), "amixer -q -c 0 cset name='Master' %d%% >/dev/null 2>&1 &", val*100/40);
	system(cmd);
}

// monitored and set by thread in keymon
int GetJack(void) {
	return settings->jack;
}
void SetJack(int value) {
	// printf("SetJack(%i)\n", value); fflush(stdout);
	
	settings->jack = value;
	SetVolume(GetVolume());
}

int getInt(char* path) {
	int i = 0;
	FILE *file = fopen(path, "r");
	if (file!=NULL) {
		fscanf(file, "%i", &i);
		fclose(file);
	}
	return i;
}

int GetHDMI(void) { return 0; }

int GetMute(void) { return 0; }
void SetMute(int value) {}

