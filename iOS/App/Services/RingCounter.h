// Lock-free position counter shared by the realtime audio thread and the reader queue.
#include <stdatomic.h>
#include <stdint.h>
#include <stdlib.h>

typedef struct RingCounter RingCounter;
struct RingCounter { _Atomic uint64_t value; };

static inline RingCounter * _Nonnull RingCounterCreate(void) {
    RingCounter *counter = (RingCounter *)calloc(1, sizeof(RingCounter));
    if (!counter) abort();
    return counter;
}
static inline void RingCounterDestroy(RingCounter * _Nonnull counter) { free(counter); }
static inline uint64_t RingCounterLoad(RingCounter * _Nonnull counter) {
    return atomic_load_explicit(&counter->value, memory_order_acquire);
}
static inline void RingCounterStore(RingCounter * _Nonnull counter, uint64_t value) {
    atomic_store_explicit(&counter->value, value, memory_order_release);
}
