//========= Copyright Valve Corporation, All rights reserved. ============//
#if defined(__MINGW32__) && defined(__cplusplus) && !defined(min) && !defined(max)
// the C++ standard library has to be seen before min and max become macros
extern "C++"
{
#include <algorithm>
#include <functional>
#include <limits>
#include <map>
#include <memory>
#include <string>
#include <vector>
}
#endif

#if !defined(POSIX)
#ifndef min
	#define min(a,b)  (((a) < (b)) ? (a) : (b))
#endif
#ifndef max
	#define max(a,b)  (((a) > (b)) ? (a) : (b))
#endif
#endif
