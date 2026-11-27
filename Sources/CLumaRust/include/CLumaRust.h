#include <stdint.h>
void *luma_create(void);
void luma_destroy(void *engine);
int32_t luma_index(void *engine, const char *json);
char *luma_search(void *engine, const char *json);
void luma_string_free(char *string);
