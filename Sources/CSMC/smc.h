#ifndef TIDE_SMC_H
#define TIDE_SMC_H
#include <stdint.h>
int  tide_smc_open(void);
void tide_smc_close(void);
/// Reads a key and decodes it to a double. Returns 0 on success.
int  tide_smc_read(const char *key, double *out, char typeOut[5]);
/// Number of keys, and the key name at an index.
int  tide_smc_count(void);
int  tide_smc_key_at(int index, char keyOut[5]);
/// Encodes value in the key's native type and writes it (root only).
int  tide_smc_write(const char *key, double value);
#endif
