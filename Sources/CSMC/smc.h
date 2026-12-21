#ifndef ONSET_SMC_H
#define ONSET_SMC_H
#include <stdint.h>
int  onset_smc_open(void);
void onset_smc_close(void);
/// Reads a key and decodes it to a double. Returns 0 on success.
int  onset_smc_read(const char *key, double *out, char typeOut[5]);
/// Number of keys, and the key name at an index.
int  onset_smc_count(void);
int  onset_smc_key_at(int index, char keyOut[5]);
/// Encodes value in the key's native type and writes it (root only).
int  onset_smc_write(const char *key, double value);
#endif
