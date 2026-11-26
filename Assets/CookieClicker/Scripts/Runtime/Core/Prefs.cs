using System.Globalization;
using UnityEngine;
#if UNITY_WEBGL && !UNITY_EDITOR
using System.Runtime.InteropServices;
#endif

namespace CookieClicker.Core
{
    /// <summary>
    /// PlayerPrefs와 같은 저장소. 웹에서는 게임을 업데이트해 주소가 바뀌어도 남도록 localStorage에도 함께 쓴다.
    /// 읽을 때는 localStorage를 먼저 보고, 없으면(예전 세이브·localStorage가 막힌 브라우저) PlayerPrefs를 본다.
    /// </summary>
    public static class Prefs
    {
#if UNITY_WEBGL && !UNITY_EDITOR
        [DllImport("__Internal")] private static extern int CookieWeb_StorageHas(string key);
        [DllImport("__Internal")] private static extern string CookieWeb_StorageGet(string key);
        [DllImport("__Internal")] private static extern void CookieWeb_StorageSet(string key, string value);
        [DllImport("__Internal")] private static extern void CookieWeb_StorageDelete(string key);

        // itch.io의 다른 게임과 같은 저장소를 쓰므로 이름을 구분한다.
        private static string WebKey(string key) => "minseo.nakgopsae." + key;
        private static bool WebHas(string key) => CookieWeb_StorageHas(WebKey(key)) != 0;
        private static string WebGet(string key) => CookieWeb_StorageGet(WebKey(key));
        private static void WebSet(string key, string value) => CookieWeb_StorageSet(WebKey(key), value);
        private static void WebDelete(string key) => CookieWeb_StorageDelete(WebKey(key));
#else
        private static bool WebHas(string key) => false;
        private static string WebGet(string key) => string.Empty;
        private static void WebSet(string key, string value) { }
        private static void WebDelete(string key) { }
#endif

        public static bool HasKey(string key) => WebHas(key) || PlayerPrefs.HasKey(key);

        public static string GetString(string key, string fallback = "") =>
            WebHas(key) ? WebGet(key) : PlayerPrefs.GetString(key, fallback);

        public static int GetInt(string key, int fallback = 0) =>
            WebHas(key) && int.TryParse(WebGet(key), NumberStyles.Integer, CultureInfo.InvariantCulture, out int value)
                ? value : PlayerPrefs.GetInt(key, fallback);

        public static float GetFloat(string key, float fallback = 0f) =>
            WebHas(key) && float.TryParse(WebGet(key), NumberStyles.Float, CultureInfo.InvariantCulture, out float value)
                ? value : PlayerPrefs.GetFloat(key, fallback);

        public static void SetString(string key, string value)
        {
            PlayerPrefs.SetString(key, value);
            WebSet(key, value);
        }

        public static void SetInt(string key, int value)
        {
            PlayerPrefs.SetInt(key, value);
            WebSet(key, value.ToString(CultureInfo.InvariantCulture));
        }

        public static void SetFloat(string key, float value)
        {
            PlayerPrefs.SetFloat(key, value);
            WebSet(key, value.ToString("R", CultureInfo.InvariantCulture));
        }

        public static void DeleteKey(string key)
        {
            PlayerPrefs.DeleteKey(key);
            WebDelete(key);
        }

        public static void Save() => PlayerPrefs.Save();
    }
}
