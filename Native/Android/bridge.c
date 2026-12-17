// JNI entry point; jni.h exists only in the Android NDK, so host builds compile this file empty.
#ifdef __ANDROID__
#include <jni.h>
#include <stdlib.h>
#include <string.h>
extern char *hafi(const char *, const char *, jint, const char *);
static char *copyBytes(JNIEnv *env, jbyteArray bytes) {
    jsize len = (*env)->GetArrayLength(env, bytes);
    char *buffer = calloc((size_t)len + 1, 1);
    if (buffer) (*env)->GetByteArrayRegion(env, bytes, 0, len, (jbyte *)buffer);
    return buffer;
}
JNIEXPORT jbyteArray JNICALL Java_bi_hafi_nativepreview_MainActivity_update(
    JNIEnv *env, jclass clazz, jbyteArray old, jbyteArray key, jint index, jbyteArray field) {
    char *s=copyBytes(env,old), *k=copyBytes(env,key), *f=copyBytes(env,field);
    char *out=(s && k && f) ? hafi(s,k,index,f) : NULL;
    free(s); free(k); free(f);
    if (!out) return NULL;
    jsize len=(jsize)strlen(out);
    jbyteArray bytes=(*env)->NewByteArray(env,len);
    if(bytes) (*env)->SetByteArrayRegion(env,bytes,0,len,(jbyte *)out);
    free(out);
    return bytes;
}
#endif
