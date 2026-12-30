// MeuKPGX01: interface language (Portuguese by default, English optional).
// Included at the end of api.c. Every text MinUI draws goes through
// TTF_RenderUTF8_Blended / TTF_SizeUTF8, which api.h redirects here, so a
// string found in the table below is swapped for the other language. Texts
// that are not in the table (game names, core options) are drawn as they are.
// The table works both ways: English source strings show in Portuguese, and
// the few Portuguese names (tool folders) show in English.
//
// The language lives in SHARED_USERDATA_PATH/language: "en" = English,
// anything else (or no file) = Portuguese. Tools > "Idioma - Language" switches.

static const char* tr_table[][2] = {
	// main menu and lists
	{"Tools",				"Ferramentas"},
	{"Recently Played",		"Jogados recentemente"},
	{"Favorites",			"Favoritos"},
	{"Collections",			"Coleções"},
	{"Empty folder",		"Pasta vazia"},
	{"Empty Slot",			"Espaço vazio"},
	{"No Preview",			"Sem imagem"},
	{"Sega Genesis",		"Mega Drive"},
	// tools (folder names)
	{"Clock",				"Relógio"},
	{"Input",				"Testar controles"},
	{"Power off",			"Desligar o console"},
	{"Back to EmulationStation", "Voltar ao EmulationStation"},
	{"Disable MinUI at boot", "Desativar MinUI no boot"},
	{"Power LED",			"LED de energia"},
	// button hints
	{"OPEN",				"ABRIR"},
	{"BACK",				"VOLTAR"},
	{"OKAY",				"OK"},
	{"RUN",					"JOGAR"},
	{"RUN2",				"JOGAR2"},
	{"CANCEL",				"CANCELAR"},
	{"SET",					"SALVAR"},
	{"BRIGHTNESS",			"BRILHO"},
	{"12 HOUR",				"12 HORAS"},
	{"24 HOUR",				"24 HORAS"},
	{"MODE",				"MODO"},
	{"UP/DOWN",				"CIMA/BAIXO"},
	{"RSM",					"CONT."},
	{"SLP",					"SUSP."},
	{"OFF",					"DESL."},
	{"HIDE",				"OCULTAR"},
	{"BOXART",				"CAPA"},
	{"QUIT",				"SAIR"},
	// display modes (FN screen)
	{"Standard",			"Padrão"},
	{"Simple (no Setting)",	"Simples (sem ajustes)"},
	{"Fancy (Boxart + State)", "Visual (capas e estados)"},
	// FN screen
	{"System",				"Sistema"},
	{"Model",				"Modelo"},
	{"Processor",			"Processador"},
	{"Graphics",			"Gráficos"},
	{"Memory",				"Memória"},
	{"Card",				"Cartão"},
	{"Games",				"Jogos"},
	{"Screen",				"Tela"},
	{"Mode",				"Modo"},
	{"Network",				"Rede"},
	{"%ld cores%s",			"%ld núcleos%s"},
	{"%ld MB (%ld MB free)", "%ld MB (%ld MB livres)"},
	{"%s microSD",			"microSD de %s"},
	{"%s free of %s",		"%s livres de %s"},
	// in-game menu
	{"Continue",			"Continuar"},
	{"Save",				"Salvar"},
	{"Load",				"Carregar"},
	{"Options",				"Opções"},
	{"Quit",				"Sair"},
	{"Disc %i",				"Disco %i"},
	{"Frontend",			"Interface"},
	{"Emulator",			"Emulador"},
	{"Cheats",				"Trapaças"},
	{"Controls",			"Controles"},
	{"Shortcuts",			"Atalhos"},
	{"Save Changes",		"Salvar ajustes"},
	{"Save for console",	"Salvar para o sistema"},
	{"Save for game",		"Salvar para este jogo"},
	{"Restore defaults",	"Voltar ao padrão"},
	{"Using defaults.",		"Usando o padrão."},
	{"Using console config.", "Usando ajustes do sistema."},
	{"Using game config.",	"Usando ajustes deste jogo."},
	{"Saved for console.",	"Salvo para o sistema."},
	{"Saved for game.",		"Salvo para este jogo."},
	{"Restored console defaults.", "Padrão do sistema restaurado."},
	{"Restored defaults.",	"Padrão restaurado."},
	{"This core has no options.", "Este emulador não tem opções."},
	{"Press A to set and X to clear.", "A para definir, X para limpar."},
	{"Controller",			"Controle"},
	{"Select the type of controller.", "Escolha o tipo de controle."},
	{"MapABXYtoRightStick",	"ABXY no analógico direito"},
	{"Map ABXY buttons to right stick.", "Usa o analógico direito como ABXY."},
	{"MapLeftSticktoDPad",	"Analógico esquerdo como direcional"},
	{"Map left stick to DPad buttons.", "Usa o analógico esquerdo como direcional."},
	// frontend options
	{"Screen Scaling",		"Tamanho da imagem"},
	{"Native uses integer scaling.\nAspect uses core reported aspect ratio.\nExtended is like aspect but the it extends the image to fit 3/4 of screen.\nFullscreen has non-squarepixels.\nForce 4:3 and 3:2 guess what?",
	 "Nativo: aumenta só em múltiplos inteiros.\nProporção: mantém a proporção do jogo.\nEstendido: como Proporção, mas ocupa 3/4 da tela.\nTela cheia: estica a imagem (pixels deformados).\nForçar 4:3 e 3:2: usam essas proporções."},
	{"Max Upscale",			"Aumento máximo"},
	{"Select the maximum upscale factor.", "Escolha o maior aumento da imagem."},
	{"Screen Effect",		"Efeito de tela"},
	{"Grid simulates an LCD grid.\nLine simulates CRT scanlines.\nEffects usually look best at native scaling.",
	 "Grade imita a tela de LCD.\nLinhas imita as linhas de TV antiga.\nFicam melhores com o tamanho Nativo."},
	{"Screen Scaler",		"Suavização"},
	{"Sharp uses bilinear sharp sampling\nNear uses nearest neighbor sampling (forced when scaling=native).",
	 "Nítido: suaviza mantendo a nitidez.\nPixel: sem suavização (sempre usado no tamanho Nativo)."},
	{"Prevent Tearing",		"Evitar cortes na imagem"},
	{"Wait for vsync before drawing the next frame.\nLenient only waits when within frame budget.\nStrict always waits.",
	 "Espera a tela atualizar antes de desenhar.\nFlexível: só espera quando há tempo.\nRígido: sempre espera."},
	{"CPU Speed",			"Velocidade do processador"},
	{"Over- or underclock the CPU to prioritize\npure performance or power savings.",
	 "Mais velocidade ou mais economia de bateria."},
	{"Thread Core",			"Emulação em paralelo"},
	{"Move emulation to a thread.\nPrevents audio crackle but may\ncause dropped frames.",
	 "Roda a emulação em separado.\nEvita estalos no som, mas pode\npular quadros."},
	{"Debug HUD",			"Informações na tela"},
	{"Show frames per second, cpu load,\nresolution, and scaler information.",
	 "Mostra quadros por segundo, uso do\nprocessador, resolução e tamanho."},
	{"Max FF Speed",		"Velocidade do avanço rápido"},
	{"Fast forward will not exceed the\nselected speed (but may be less\ndepending on game and emulator).",
	 "O avanço rápido não passa desta\nvelocidade (pode ser menor,\nconforme o jogo e o emulador)."},
	{"Play as Player",		"Jogar como jogador"},
	{"Set the current player controller\ncan be changed during the game\ndepending on game and emulator.",
	 "Escolhe qual jogador você controla;\npode mudar durante o jogo,\nconforme o jogo e o emulador."},
	// option values
	{"Off",					"Desligado"},
	{"On",					"Ligado"},
	{"Native",				"Nativo"},
	{"Aspect",				"Proporção"},
	{"Extended",			"Estendido"},
	{"Fullscreen",			"Tela cheia"},
	{"Force 4:3",			"Forçar 4:3"},
	{"Force 3:2",			"Forçar 3:2"},
	{"None",				"Nenhum"},
	{"Line",				"Linhas"},
	{"Grid",				"Grade"},
	{"Near",				"Pixel"},
	{"Sharp",				"Nítido"},
	{"Lenient",				"Flexível"},
	{"Strict",				"Rígido"},
	{"Powersave",			"Economia"},
	{"Performance",			"Desempenho"},
	{"Max",					"Máximo"},
	// controls
	{"Up",					"Cima"},
	{"Down",				"Baixo"},
	{"Left",				"Esquerda"},
	{"Right",				"Direita"},
	{"A Button",			"Botão A"},
	{"B Button",			"Botão B"},
	{"X Button",			"Botão X"},
	{"Y Button",			"Botão Y"},
	{"L1 Button",			"Botão L1"},
	{"R1 Button",			"Botão R1"},
	{"L2 Button",			"Botão L2"},
	{"R2 Button",			"Botão R2"},
	{"L3 Button",			"Botão L3"},
	{"R3 Button",			"Botão R3"},
	{"NONE",				"NENHUM"},
	// shortcuts
	{"Save State",			"Salvar estado"},
	{"Load State",			"Carregar estado"},
	{"Reset Game",			"Reiniciar jogo"},
	{"Save & Quit",			"Salvar e sair"},
	{"Cycle Scaling",		"Trocar tamanho"},
	{"Cycle Effect",		"Trocar efeito"},
	{"Toggle FF",			"Avanço rápido (liga/desliga)"},
	{"Hold FF",				"Avanço rápido (segurar)"},
	// power
	{"Powering off",		"Desligando"},
	{"Power off now",		"Desligar agora"},
	{"Quicksave created,\npowering off", "Jogo salvo,\ndesligando"},
	{"Quicksave created,\npower off now", "Jogo salvo,\ndesligar agora"},
	{NULL, NULL}
};

static int lang_pt = -1;
int LANG_isPT(void) {
	if (lang_pt<0) {
		lang_pt = 1;
		FILE* f = fopen(SHARED_USERDATA_PATH "/language", "r");
		if (f) {
			char buf[8] = {0};
			if (fgets(buf, sizeof(buf), f) && !strncmp(buf, "en", 2)) lang_pt = 0;
			fclose(f);
		}
	}
	return lang_pt;
}

const char* TR(const char* s) {
	if (!s || !*s) return s;
	int to = LANG_isPT() ? 1 : 0;
	int from = !to;
	for (int i=0; tr_table[i][0]; i++) {
		if (!strcmp(s, tr_table[i][from])) return tr_table[i][to];
	}
	return s;
}

// the real SDL_ttf calls: the name in parentheses is not replaced by the macro
SDL_Surface* TR_RenderUTF8_Blended(TTF_Font* font, const char* text, SDL_Color fg) {
	return (TTF_RenderUTF8_Blended)(font, TR(text), fg);
}
int TR_SizeUTF8(TTF_Font* font, const char* text, int* w, int* h) {
	return (TTF_SizeUTF8)(font, TR(text), w, h);
}
