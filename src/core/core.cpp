#include "core/core.hpp"

const char *core_config_name() {
#ifdef NDEBUG
    return "release";
#else
    return "debug";
#endif
}
