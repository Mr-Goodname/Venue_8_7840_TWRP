#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#include <hardware/keymaster0.h>

int main(void)
{
    uint8_t blob[2048], message[256];
    uint32_t blob_size;
    if (fread(&blob_size, sizeof(blob_size), 1, stdin) != 1 ||
        blob_size == 0 || blob_size > sizeof(blob) ||
        fread(blob, 1, blob_size, stdin) != blob_size ||
        fread(message, 1, sizeof(message), stdin) != sizeof(message)) {
        return 1;
    }

    void *library = dlopen("/tmp/venue-stock-system/lib/hw/keystore.moorefield.so", RTLD_NOW);
    if (!library) {
        fprintf(stderr, "Intel Keymaster: %s\n", dlerror());
        return 1;
    }
    hw_module_t *module = dlsym(library, HAL_MODULE_INFO_SYM_AS_STR);
    hw_device_t *device = NULL;
    if (!module || !module->methods || !module->methods->open ||
        module->methods->open(module, "keymaster", &device) != 0 || !device) {
        fprintf(stderr, "Cannot open Intel Keymaster\n");
        dlclose(library);
        return 1;
    }

    keymaster0_device_t *keymaster = (keymaster0_device_t *)device;
    keymaster_rsa_sign_params_t params = {DIGEST_NONE, PADDING_NONE};
    uint8_t *signature = NULL;
    size_t signature_size = 0;
    int status = keymaster->sign_data(keymaster, &params, blob, blob_size, message,
                                     sizeof(message), &signature, &signature_size);
    if (status == 0 && signature_size == sizeof(message) && signature) {
        status = fwrite(signature, 1, signature_size, stdout) == signature_size && fflush(stdout) == 0 ? 0 : 1;
    } else {
        fprintf(stderr, "Intel Keymaster signing failed (%d)\n", status);
        status = 1;
    }
    free(signature);
    device->close(device);
    dlclose(library);
    return status != 0;
}
