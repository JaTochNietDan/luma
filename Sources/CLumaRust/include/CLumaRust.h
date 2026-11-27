#include <stdint.h>
#include <stddef.h>
void *luma_create(void);
void luma_destroy(void *engine);
int32_t luma_index(void *engine, const char *json);
void luma_set_vector(void *engine, const char *id, const float *vector, size_t length);
char *luma_search(void *engine, const char *json);
void luma_string_free(char *string);
