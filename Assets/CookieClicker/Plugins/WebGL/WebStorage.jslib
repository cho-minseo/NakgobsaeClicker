// itch.io는 새로 올릴 때마다 게임 주소가 바뀌어서, 주소별로 나뉘는 PlayerPrefs가 사라진다.
// 같은 사이트 안에서는 유지되는 localStorage에도 저장한다. 막혀 있는 브라우저에서는 조용히 실패한다.
mergeInto(LibraryManager.library, {
  CookieWeb_StorageHas: function (key) {
    try { return localStorage.getItem(UTF8ToString(key)) === null ? 0 : 1; } catch (e) { return 0; }
  },
  CookieWeb_StorageGet: function (key) {
    var value = "";
    try { value = localStorage.getItem(UTF8ToString(key)) || ""; } catch (e) { }
    var size = lengthBytesUTF8(value) + 1;
    var buffer = _malloc(size);
    stringToUTF8(value, buffer, size);
    return buffer;
  },
  CookieWeb_StorageSet: function (key, value) {
    var k = UTF8ToString(key);
    try { localStorage.setItem(k, UTF8ToString(value)); }
    catch (e) { try { localStorage.removeItem(k); } catch (e2) { } }
  },
  CookieWeb_StorageDelete: function (key) {
    try { localStorage.removeItem(UTF8ToString(key)); } catch (e) { }
  }
});
