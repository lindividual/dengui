// JNI bridge for the dengui Android semantic shell.
//
// Architecture mirrors the iOS host: a host-owned runtime loop drives the
// MoonBit core by calling its exported FFI functions. Here the loop lives
// in this C file on a dedicated pthread; events arrive from Kotlin through
// a blocking queue (polled via JNI), and rendered op batches are pushed
// back to Kotlin through the onOps callback.
//
// Event encoding shared with DengCore.kt:
//   0 ui_event(handler, payload)   1 key(name)     2 input_focused
//   3 output_ack(seq)              5 platform_info(json)
//   6 debug_command(line) -> onDebugResponse
#include <android/log.h>
#include <jni.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define LOG_TAG "DengCore"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

typedef uint16_t *moonbit_string_t;

void moonbit_init(void);
moonbit_string_t moonbit_make_string_raw(int32_t size);
void moonbit_decref(void *obj);
void deng_setup(void);
moonbit_string_t deng_ops(void);
int32_t deng_dirty(void);
void deng_ui_event(int32_t handler_id, const uint16_t *payload);
void deng_host_event(const uint16_t *payload);
void deng_semantic_key(const uint16_t *name);
void deng_semantic_input_focused(void);
void deng_output_ack(int64_t seq, int32_t stage);
void deng_platform_info(const uint16_t *json);
void deng_geometry_flush(int64_t output_seq, int64_t revision);
void deng_tick(void);
int32_t deng_tick_interval_ms(void);
moonbit_string_t deng_debug_command(const uint16_t *line);
moonbit_string_t deng_audio_intent(void);
void deng_audio_position(double position);

static JavaVM *g_vm;
static jobject g_host;
static jmethodID m_poll_event;
static jmethodID m_on_ops;
static jmethodID m_on_debug_response;
static jmethodID m_on_audio_intent;
static jmethodID m_int_value;
static jmethodID m_long_value;
static int g_started = 0;

static int32_t moonbit_string_len(const uint16_t *s) {
  return (int32_t)((const uint32_t *)s)[-1];
}

static JNIEnv *attach_env(int *did_attach) {
  *did_attach = 0;
  if (!g_vm) return NULL;
  JNIEnv *env = NULL;
  jint status = (*g_vm)->GetEnv(g_vm, (void **)&env, JNI_VERSION_1_6);
  if (status == JNI_OK) return env;
  status = (*g_vm)->AttachCurrentThread(g_vm, &env, NULL);
  if (status != JNI_OK) return NULL;
  *did_attach = 1;
  return env;
}

static void detach_if_needed(int did_attach) {
  if (did_attach && g_vm) (*g_vm)->DetachCurrentThread(g_vm);
}

static moonbit_string_t copy_jstring(JNIEnv *env, jstring value) {
  if (!value) value = (*env)->NewStringUTF(env, "");
  jsize len = (*env)->GetStringLength(env, value);
  const jchar *chars = (*env)->GetStringChars(env, value, NULL);
  moonbit_string_t copy = moonbit_make_string_raw(len);
  if (copy && chars) memcpy(copy, chars, (size_t)len * sizeof(uint16_t));
  if (chars) (*env)->ReleaseStringChars(env, value, chars);
  return copy;
}

static void delete_local(JNIEnv *env, jobject obj) {
  if (obj) (*env)->DeleteLocalRef(env, obj);
}

static long monotonic_ms(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return ts.tv_sec * 1000L + ts.tv_nsec / 1000000L;
}

static void push_moonbit_string(JNIEnv *env, const uint16_t *str, jmethodID method) {
  if (!str) return;
  int32_t len = moonbit_string_len(str);
  jstring copy = (*env)->NewString(env, (const jchar *)str, len);
  moonbit_decref((void *)str);
  if (copy) {
    (*env)->CallVoidMethod(env, g_host, method, copy);
    delete_local(env, (jobject)copy);
  }
}

static void dispatch_event_array(JNIEnv *env, jobjectArray arr) {
  if (!arr) return;
  jobject type_obj = (*env)->GetObjectArrayElement(env, arr, 0);
  jobject handler_obj = (*env)->GetObjectArrayElement(env, arr, 1);
  jstring payload = (jstring)(*env)->GetObjectArrayElement(env, arr, 2);
  jobject seq_obj = (*env)->GetObjectArrayElement(env, arr, 3);
  jint type = (*env)->CallIntMethod(env, type_obj, m_int_value);
  jint handler = (*env)->CallIntMethod(env, handler_obj, m_int_value);
  jlong seq = (*env)->CallLongMethod(env, seq_obj, m_long_value);
  delete_local(env, type_obj);
  delete_local(env, handler_obj);
  delete_local(env, seq_obj);

  if (type == 0) {
    moonbit_string_t text = copy_jstring(env, payload);
    deng_ui_event(handler, text);
    moonbit_decref(text);
  } else if (type == 1) {
    moonbit_string_t name = copy_jstring(env, payload);
    deng_semantic_key(name);
    moonbit_decref(name);
  } else if (type == 2) {
    deng_semantic_input_focused();
  } else if (type == 3) {
    // stage 1 = mirror_applied: Compose applied the op batch to the tree.
    deng_output_ack((int64_t)seq, 1);
  } else if (type == 5) {
    moonbit_string_t json = copy_jstring(env, payload);
    deng_platform_info(json);
    moonbit_decref(json);
  } else if (type == 7) {
    deng_geometry_flush((int64_t)seq, (int64_t)handler);
  } else if (type == 6) {
    moonbit_string_t line = copy_jstring(env, payload);
    moonbit_string_t response = deng_debug_command(line);
    moonbit_decref(line);
    push_moonbit_string(env, response, m_on_debug_response);
  } else if (type == 8) {
    moonbit_string_t intent = deng_audio_intent();
    push_moonbit_string(env, intent, m_on_audio_intent);
  } else if (type == 9) {
    const jchar *chars = payload
        ? (*env)->GetStringChars(env, payload, NULL) : NULL;
    if (chars) {
      // payload is UTF-16; positions are ascii, so a narrow copy parses fine
      char narrow[48];
      jsize n = (*env)->GetStringLength(env, payload);
      if (n > 40) n = 40;
      for (jsize i = 0; i < n; i++) narrow[i] = (char)chars[i];
      narrow[n] = 0;
      (*env)->ReleaseStringChars(env, payload, chars);
      deng_audio_position(strtod(narrow, NULL));
    }
  } else if (type == 10) {
    moonbit_string_t text = copy_jstring(env, payload);
    deng_host_event(text);
    moonbit_decref(text);
  }
  delete_local(env, (jobject)payload);
  delete_local(env, (jobject)arr);
}

static void pull_ops(JNIEnv *env) {
  if (!g_host || !m_on_ops || deng_dirty() == 0) return;
  const uint16_t *json = deng_ops();
  push_moonbit_string(env, json, m_on_ops);
}

static void *core_main(void *unused) {
  (void)unused;
  int attached = 0;
  JNIEnv *env = attach_env(&attached);
  if (!env) {
    LOGE("core thread failed to attach");
    return NULL;
  }
  moonbit_init();
  deng_setup();
  int32_t tick_ms = deng_tick_interval_ms();
  moonbit_string_t audio_probe = deng_audio_intent();
  int has_audio = audio_probe && moonbit_string_len(audio_probe) > 0;
  if (audio_probe) moonbit_decref((void *)audio_probe);
  if (has_audio && tick_ms > 0) {
    LOGI("audio contract present; tick fallback suppressed");
    tick_ms = 0;
  }
  long next_tick = tick_ms > 0 ? monotonic_ms() + tick_ms : 0;
  LOGI("core running (tick_ms=%d)", (int)tick_ms);

  while (1) {
    int timeout = 20;
    if (tick_ms > 0 && tick_ms < timeout) timeout = tick_ms;
    for (int round = 0; round < 24; round++) {
      jobjectArray arr = (jobjectArray)(*env)->CallObjectMethod(
          env, g_host, m_poll_event, round == 0 ? (jlong)timeout : (jlong)0);
      if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionDescribe(env);
        (*env)->ExceptionClear(env);
        break;
      }
      if (!arr) break;
      dispatch_event_array(env, arr);
    }
    if (tick_ms > 0 && monotonic_ms() >= next_tick) {
      deng_tick();
      next_tick = monotonic_ms() + tick_ms;
    }
    pull_ops(env);
  }
  return NULL;
}

JNIEXPORT void JNICALL Java_ai_dengui_compose_DengCore_nativeStart(
    JNIEnv *env, jobject thiz, jstring home_dir, jint debug_port) {
  (void)debug_port;
  if (g_started) {
    jobject replacement = (*env)->NewGlobalRef(env, thiz);
    if (replacement) {
      if (g_host) (*env)->DeleteGlobalRef(env, g_host);
      g_host = replacement;
    }
    return;
  }
  const char *home = (*env)->GetStringUTFChars(env, home_dir, NULL);
  if (home) {
    setenv("HOME", home, 1);
    (*env)->ReleaseStringUTFChars(env, home_dir, home);
  }

  jclass cls = (*env)->GetObjectClass(env, thiz);
  m_poll_event = (*env)->GetMethodID(env, cls, "pollEvent", "(J)[Ljava/lang/Object;");
  m_on_ops = (*env)->GetMethodID(env, cls, "onOps", "(Ljava/lang/String;)V");
  m_on_debug_response = (*env)->GetMethodID(env, cls, "onDebugResponse", "(Ljava/lang/String;)V");
  m_on_audio_intent = (*env)->GetMethodID(env, cls, "onAudioIntent", "(Ljava/lang/String;)V");
  jclass integer_cls = (*env)->FindClass(env, "java/lang/Integer");
  jclass long_cls = (*env)->FindClass(env, "java/lang/Long");
  m_int_value = (*env)->GetMethodID(env, integer_cls, "intValue", "()I");
  m_long_value = (*env)->GetMethodID(env, long_cls, "longValue", "()J");
  delete_local(env, (jobject)integer_cls);
  delete_local(env, (jobject)long_cls);
  delete_local(env, (jobject)cls);

  if (!m_poll_event || !m_on_ops || !m_on_debug_response || !m_int_value || !m_long_value) {
    LOGE("missing DengCore bridge methods");
    return;
  }
  g_host = (*env)->NewGlobalRef(env, thiz);
  if (!g_host) {
    LOGE("failed to retain DengCore bridge");
    return;
  }
  g_started = 1;
  pthread_t thread;
  int rc = pthread_create(&thread, NULL, core_main, NULL);
  if (rc != 0) {
    LOGE("pthread_create failed: %d", rc);
    (*env)->DeleteGlobalRef(env, g_host);
    g_host = NULL;
    g_started = 0;
  }
}

JNIEXPORT jint JNICALL JNI_OnLoad(JavaVM *vm, void *reserved) {
  (void)reserved;
  g_vm = vm;
  return JNI_VERSION_1_6;
}
