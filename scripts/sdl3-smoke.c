/* Synthetic SDL3 smoke only; no VCMI or commercial game data. */
#include <SDL3/SDL.h>
#include <SDL3_image/SDL_image.h>
#include <SDL3_ttf/SDL_ttf.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#define STEP(x) do { fprintf(stderr, "BEGIN %s\n", #x); fflush(stderr); } while (0)
#define CHECK(x) do { STEP(x); if (!(x)) { fprintf(stderr, "%s: %s\n", #x, SDL_GetError()); return 1; } fprintf(stderr, "OK %s\n", #x); } while (0)
int main(int argc, char **argv)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    setvbuf(stderr, NULL, _IONBF, 0);
    CHECK(argc == 2);
    CHECK(SDL_Init(SDL_INIT_VIDEO));
    const char *driver = SDL_GetCurrentVideoDriver();
    const char *expected = getenv("SDL_VIDEO_DRIVER");
    CHECK(driver && expected && strcmp(driver, expected) == 0);
    CHECK(TTF_Init());
    STEP(SDL_CreateWindow("VCMI SDL3 QA", 64, 64, SDL_WINDOW_HIDDEN));
    SDL_Window *window = SDL_CreateWindow("VCMI SDL3 QA", 64, 64, SDL_WINDOW_HIDDEN);
    CHECK(window);
    STEP(SDL_CreateRenderer(window, "software"));
    SDL_Renderer *renderer = SDL_CreateRenderer(window, "software");
    CHECK(renderer);
    STEP(IMG_Load(argv[1]));
    SDL_Surface *surface = IMG_Load(argv[1]);
    CHECK(surface && surface->w == 2 && surface->h == 2);
    STEP(SDL_CreateTextureFromSurface(renderer, surface));
    SDL_Texture *texture = SDL_CreateTextureFromSurface(renderer, surface);
    CHECK(texture);
    CHECK(SDL_RenderClear(renderer));
    CHECK(SDL_RenderTexture(renderer, texture, NULL, NULL));
    CHECK(SDL_RenderPresent(renderer));
    const int version = SDL_GetVersion();
    fprintf(stderr, "Rendering checks passed; starting cleanup\n");
    STEP(SDL_DestroyTexture(texture));
    SDL_DestroyTexture(texture);
    STEP(SDL_DestroySurface(surface));
    SDL_DestroySurface(surface);
    STEP(SDL_DestroyRenderer(renderer));
    SDL_DestroyRenderer(renderer);
    STEP(SDL_DestroyWindow(window));
    SDL_DestroyWindow(window);
    STEP(TTF_Quit());
    TTF_Quit();
    STEP(SDL_Quit());
    SDL_Quit();
    printf("SDL version %d; PNG/texture/window/TTF PASS (including cleanup)\n", version);
    return 0;
}
