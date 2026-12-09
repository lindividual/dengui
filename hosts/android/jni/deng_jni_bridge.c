#include <jni.h>
#include <pthread.h>
#include <stdint.h>
#include <string.h>

extern void moonbit_init(void);
typedef uint16_t *moonbit_string_t;
extern moonbit_string_t moonbit_make_string_raw(int32_t size);
extern void moonbit_decref(void *obj);

static inline int32_t deng_moonbit_string_len(const uint16_t *s) {
  return s ? (int32_t)((const uint32_t *)s)[-1] : 0;
}

extern void deng_setup(void);
extern const uint16_t *deng_snapshot(void);
extern const uint16_t *deng_dispatch(const uint16_t *event_json);
extern const uint16_t *deng_resolve(int32_t effect_id, const uint16_t *result_json);
extern const uint16_t *deng_set_env(const uint16_t *env_json);
extern const uint16_t *deng_debug(const uint16_t *command_json);

static pthread_mutex_t g_deng_mutex = PTHREAD_MUTEX_INITIALIZER;
static int g_initialized = 0;

static void ensure_initialized_locked(void) {
  if (!g_initialized) {
    g_initialized = 1;
    moonbit_init();
    deng_setup();
  }
}

static moonbit_string_t jstring_to_moonbit_locked(JNIEnv *env, jstring jstr) {
  if (jstr == NULL) {
    return moonbit_make_string_raw(0);
  }
  jsize len = (*env)->GetStringLength(env, jstr);
  moonbit_string_t out = moonbit_make_string_raw((int32_t)len);
  if (out == NULL) {
    return NULL;
  }
  if (len > 0) {
    const jchar *chars = (*env)->GetStringChars(env, jstr, NULL);
    if (chars != NULL) {
      memcpy(out, chars, (size_t)len * sizeof(uint16_t));
      (*env)->ReleaseStringChars(env, jstr, chars);
    }
  }
  return out;
}

static jstring moonbit_to_jstring_locked(JNIEnv *env, const uint16_t *mstr) {
  if (mstr == NULL) {
    return (*env)->NewStringUTF(env, "");
  }
  int32_t len = deng_moonbit_string_len(mstr);
  jstring out = (*env)->NewString(env, (const jchar *)mstr, (jsize)(len > 0 ? len : 0));
  moonbit_decref((void *)mstr);
  return out;
}

JNIEXPORT void JNICALL
Java_ai_dengui_android_NativeBridge_nativeSetup(JNIEnv *env, jclass clazz) {
  (void)env;
  (void)clazz;
  pthread_mutex_lock(&g_deng_mutex);
  ensure_initialized_locked();
  pthread_mutex_unlock(&g_deng_mutex);
}

JNIEXPORT jstring JNICALL
Java_ai_dengui_android_NativeBridge_nativeSnapshot(JNIEnv *env, jclass clazz) {
  (void)clazz;
  pthread_mutex_lock(&g_deng_mutex);
  ensure_initialized_locked();
  const uint16_t *raw = deng_snapshot();
  jstring out = moonbit_to_jstring_locked(env, raw);
  pthread_mutex_unlock(&g_deng_mutex);
  return out;
}

JNIEXPORT jstring JNICALL
Java_ai_dengui_android_NativeBridge_nativeDispatch(
    JNIEnv *env, jclass clazz, jstring event_json) {
  (void)clazz;
  pthread_mutex_lock(&g_deng_mutex);
  ensure_initialized_locked();
  moonbit_string_t arg = jstring_to_moonbit_locked(env, event_json);
  const uint16_t *raw = (arg != NULL) ? deng_dispatch(arg) : NULL;
  if (arg != NULL) {
    moonbit_decref(arg);
  }
  jstring out = moonbit_to_jstring_locked(env, raw);
  pthread_mutex_unlock(&g_deng_mutex);
  return out;
}

JNIEXPORT jstring JNICALL
Java_ai_dengui_android_NativeBridge_nativeResolve(
    JNIEnv *env, jclass clazz, jint effect_id, jstring result_json) {
  (void)clazz;
  pthread_mutex_lock(&g_deng_mutex);
  ensure_initialized_locked();
  moonbit_string_t arg = jstring_to_moonbit_locked(env, result_json);
  const uint16_t *raw = (arg != NULL) ? deng_resolve((int32_t)effect_id, arg) : NULL;
  if (arg != NULL) {
    moonbit_decref(arg);
  }
  jstring out = moonbit_to_jstring_locked(env, raw);
  pthread_mutex_unlock(&g_deng_mutex);
  return out;
}

JNIEXPORT jstring JNICALL
Java_ai_dengui_android_NativeBridge_nativeSetEnv(
    JNIEnv *env, jclass clazz, jstring env_json) {
  (void)clazz;
  pthread_mutex_lock(&g_deng_mutex);
  ensure_initialized_locked();
  moonbit_string_t arg = jstring_to_moonbit_locked(env, env_json);
  const uint16_t *raw = (arg != NULL) ? deng_set_env(arg) : NULL;
  if (arg != NULL) {
    moonbit_decref(arg);
  }
  jstring out = moonbit_to_jstring_locked(env, raw);
  pthread_mutex_unlock(&g_deng_mutex);
  return out;
}

JNIEXPORT jstring JNICALL
Java_ai_dengui_android_NativeBridge_nativeDebug(
    JNIEnv *env, jclass clazz, jstring command_json) {
  (void)clazz;
  pthread_mutex_lock(&g_deng_mutex);
  ensure_initialized_locked();
  moonbit_string_t arg = jstring_to_moonbit_locked(env, command_json);
  const uint16_t *raw = (arg != NULL) ? deng_debug(arg) : NULL;
  if (arg != NULL) {
    moonbit_decref(arg);
  }
  jstring out = moonbit_to_jstring_locked(env, raw);
  pthread_mutex_unlock(&g_deng_mutex);
  return out;
}
