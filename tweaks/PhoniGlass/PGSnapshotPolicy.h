#ifndef PG_SNAPSHOT_POLICY_H
#define PG_SNAPSHOT_POLICY_H
#include <stdbool.h>
#include <stdint.h>
typedef struct { uint64_t generation; bool blocked; } PGSnapshotPolicy;
static inline void PGSnapshotInit(PGSnapshotPolicy *p) { p->generation = 1; p->blocked = true; }
static inline void PGSnapshotInvalidate(PGSnapshotPolicy *p) { if (++p->generation == 0) ++p->generation; }
static inline void PGSnapshotObserve(PGSnapshotPolicy *p, bool knownUnlocked) {
    if (p->blocked != !knownUnlocked) PGSnapshotInvalidate(p);
    p->blocked = !knownUnlocked;
}
static inline uint64_t PGSnapshotTicket(const PGSnapshotPolicy *p) { return p->blocked ? 0 : p->generation; }
static inline bool PGSnapshotAccept(const PGSnapshotPolicy *p, uint64_t ticket) {
    return !p->blocked && ticket != 0 && p->generation == ticket;
}
#endif
