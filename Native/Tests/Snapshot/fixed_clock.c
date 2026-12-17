#include <stdlib.h>
#include <time.h>
#include <sys/time.h>
static double fixed(void){const char*s=getenv("HAFI_FIXED_TIME");return s?atof(s):-1;}
static int my_clock_gettime(clockid_t id, struct timespec *tp){
  double f=fixed();
  if(f>=0 && id==CLOCK_REALTIME){tp->tv_sec=(time_t)f;tp->tv_nsec=(long)((f-(double)(time_t)f)*1e9);return 0;}
  return clock_gettime(id,tp);
}
static int my_gettimeofday(struct timeval *tv, void *tz){
  double f=fixed();
  if(f>=0){tv->tv_sec=(time_t)f;tv->tv_usec=(int)((f-(double)(time_t)f)*1e6);return 0;}
  return gettimeofday(tv,tz);
}
__attribute__((used)) static struct{const void*r;const void*o;} interposers[] __attribute__((section("__DATA,__interpose")))={
  {(const void*)my_clock_gettime,(const void*)clock_gettime},
  {(const void*)my_gettimeofday,(const void*)gettimeofday},
};
