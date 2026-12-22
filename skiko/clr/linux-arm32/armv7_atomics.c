// ARMv7 versions of the atomics that Debian armel's static libstdc++ takes from libgcc.
//
// Debian armel targets ARMv5, which has no atomic instructions, so libgcc's versions call helpers in
// the kernel's vector page (0xffff0fc0, 0xffff0fa0). An ARMv7 kernel may be built without that page
// (CONFIG_KUSER_HELPERS=n), and calling into it then crashes. Tizen's own libraries do not use it.
// Defining the functions here keeps libgcc's versions out of the link; check-abi.sh verifies that.
#include <stdint.h>

#define EXPORT_AS(name) __asm__(name) __attribute__((visibility("hidden"), used))

uint32_t armv7_fetch_and_add_4(volatile uint32_t* p, uint32_t v) EXPORT_AS("__sync_fetch_and_add_4");
uint32_t armv7_fetch_and_add_4(volatile uint32_t* p, uint32_t v) {
    return __atomic_fetch_add(p, v, __ATOMIC_SEQ_CST);
}

uint32_t armv7_val_compare_and_swap_4(volatile uint32_t* p, uint32_t expected, uint32_t desired)
    EXPORT_AS("__sync_val_compare_and_swap_4");
uint32_t armv7_val_compare_and_swap_4(volatile uint32_t* p, uint32_t expected, uint32_t desired) {
    __atomic_compare_exchange_n(p, &expected, desired, 0, __ATOMIC_SEQ_CST, __ATOMIC_SEQ_CST);
    return expected;
}

void armv7_synchronize(void) EXPORT_AS("__sync_synchronize");
void armv7_synchronize(void) {
    __atomic_thread_fence(__ATOMIC_SEQ_CST);
}
