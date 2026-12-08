/* Synthetic SDL3 smoke only; no VCMI or commercial game data. */
#include <SDL3/SDL.h>
#include <SDL3_image/SDL_image.h>
#include <SDL3_ttf/SDL_ttf.h>
#include <stdio.h>
#include <string.h>
#define CHECK(x) do { if (!(x)) { fprintf(stderr, "%s: %s\n", #x, SDL_GetError()); return 1; } } while (0)
int main(int argc, char **argv)
{
    CHECK(argc == 2);
    CHECK(SDL_Init(SDL_INIT_VIDEO));
    const char *driver = SDL_GetCurrentVideoDriver();
    CHECK(driver && strcmp(driver, "x11") == 0);
    CHECK(TTF_Init());
    SDL_Window *window = SDL_CreateWindow("VCMI SDL3 QA", 64, 64, SDL_WINDOW_HIDDEN);
    CHECK(window);
    SDL_Renderer *renderer = SDL_CreateRenderer(window, "software");
    CHECK(renderer);
    SDL_Surface *surface = IMG_Load(argv[1]);
    CHECK(surface && surface->w == 2 && surface->h == 2);
    SDL_Texture *texture = SDL_CreateTextureFromSurface(renderer, surface);
    CHECK(texture);
    CHECK(SDL_RenderClear(renderer));
    CHECK(SDL_RenderTexture(renderer, texture, NULL, NULL));
    CHECK(SDL_RenderPresent(renderer));
    printf("SDL version %d; driver=%s; PNG/texture/window/TTF PASS\n", SDL_GetVersion(), driver);
    SDL_DestroyTexture(texture);
    SDL_DestroySurface(surface);
    SDL_DestroyRenderer(renderer);
    SDL_DestroyWindow(window);
    TTF_Quit();
    SDL_Quit();
    return 0;
}
