using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;

namespace CookieClicker.Core
{
    /// <summary>
    /// 웹 빌드 전용: 3D 해상도를 웹 기준값(webRenderScale)으로 맞추고, 컴퓨터가 느리면 스스로 화질을 낮춘다.
    /// (WebGL과 안드로이드 앱이 같은 Mobile 화질 설정을 쓰므로, 웹만 다르게 할 값은 에셋이 아니라 여기서 바꾼다. PC·앱 빌드에서는 F3 표시만 동작.)
    /// 컴퓨터가 느리면 스스로 화질을 낮춘다. 2초마다 평균 FPS를 재서 목표보다 낮으면 한 단계씩 내린다.
    /// 1단계: 안티앨리어싱 절반 → 2단계: 끄기 → 이후: 3D 해상도(Render Scale)를 단계별로 낮춤 (UI는 그대로 선명) → 마지막: 그림자도 끄기.
    /// 한 번 내린 단계는 다시 올리지 않는다 (올렸다 내렸다 하며 주기적으로 끊기는 것보다 낫다).
    /// 바꾼 값은 URP 설정 에셋에 쓰이므로, 꺼질 때 원래 값으로 되돌려 에디터의 에셋이 바뀌지 않게 한다.
    /// F3: 화면 구석에 FPS 표시 (어디서 느린지 알려 줄 때 쓴다).
    /// </summary>
    public class AdaptiveQuality : MonoBehaviour
    {
        [Tooltip("이 FPS보다 평균이 낮으면 화질을 한 단계 내린다")]
        [SerializeField] private float targetFps = 45f;
        [Tooltip("FPS를 재는 구간(초)")]
        [SerializeField] private float sampleWindow = 2f;
        [Tooltip("켜진 직후·화면 전환 직후에는 로딩 때문에 느릴 수 있어 이 시간(초)은 재지 않는다")]
        [SerializeField] private float warmup = 3f;
        [Tooltip("안티앨리어싱을 다 끈 뒤 쓰는 단계별 3D 해상도 배율 (첫 값은 무시하고 원래 값을 쓴다)")]
        [SerializeField] private float[] renderScales = { 1f, 0.65f, 0.5f };
        [Tooltip("웹에서 처음 쓰는 3D 해상도 배율. 낮으면 화면이 뭉개져 보인다")]
        [SerializeField, Range(0.5f, 1f)] private float webRenderScale = 1f;
        [Tooltip("웹에서 쓰는 안티앨리어싱(MSAA) 샘플 수. 1이면 끔. 꺼져 있으면 건물·글자 테두리가 계단처럼 깨져 보인다")]
        [SerializeField] private int webMsaa = 4;
        [Tooltip("켜면 에디터에서도 화질을 낮춘다 (테스트용)")]
        [SerializeField] private bool runInEditor;
        [SerializeField] private InputAction toggleFpsAction = new InputAction("ToggleFps", InputActionType.Button, "<Keyboard>/f3");

        private UniversalRenderPipelineAsset asset;
        private float assetScale;
        private int assetMsaa;
        private int originalMsaa;
        private float originalScale;
        private float originalShadowDistance;
        private int level;
        private float windowTime;
        private int windowFrames;
        private int slowFrames;
        private float warmupLeft;
        private float shownFps;
        private bool showFps;
        private GUIStyle fpsStyle;

        // 안티앨리어싱 2단계 + 해상도 단계 + 그림자 끄기. 화면이 덜 뭉개지는 것부터 줄인다.
        private const int MsaaLevels = 2;
        private int MaxLevel => MsaaLevels + renderScales.Length;

        private void Awake()
        {
            asset = GraphicsSettings.currentRenderPipeline as UniversalRenderPipelineAsset;
            if (asset == null) return;
            assetScale = asset.renderScale;
            assetMsaa = asset.msaaSampleCount;
            originalMsaa = asset.msaaSampleCount;
            originalScale = asset.renderScale;
            originalShadowDistance = asset.shadowDistance;
            if (CanAdjust && !Application.isEditor)
            {
                originalScale = webRenderScale;
                asset.renderScale = webRenderScale;
                originalMsaa = webMsaa;
                asset.msaaSampleCount = webMsaa;
            }
            warmupLeft = warmup;
        }

        private void OnEnable()
        {
            toggleFpsAction.performed += OnToggleFps;
            toggleFpsAction.Enable();
        }

        private void OnDisable()
        {
            toggleFpsAction.performed -= OnToggleFps;
            toggleFpsAction.Disable();
        }

        private void OnDestroy() => Restore();
        private void OnApplicationQuit() => Restore();

        private void Update()
        {
            float dt = Time.unscaledDeltaTime;
            // 탭을 바꾸거나 페이지를 스크롤해서 게임이 멈췄다 돌아온 프레임, 창에 초점이 없는 동안은 컴퓨터가 느린 게 아니다.
            // 이런 구간을 재면 멀쩡한 컴퓨터도 화질이 영영 낮아지므로 버리고 처음부터 다시 잰다.
            // (느린 프레임이 연달아 오면 진짜로 느린 것이므로 잰다)
            slowFrames = dt > 0.25f ? slowFrames + 1 : 0;
            if (slowFrames == 1 || !Application.isFocused)
            {
                windowTime = 0f;
                windowFrames = 0;
                return;
            }
            windowTime += dt;
            windowFrames++;
            if (windowTime < sampleWindow) return;

            float fps = windowFrames / windowTime;
            windowTime = 0f;
            windowFrames = 0;
            shownFps = fps;

            if (warmupLeft > 0f)
            {
                warmupLeft -= sampleWindow;
                return;
            }
            if (!CanAdjust || fps >= targetFps || level >= MaxLevel) return;

            level++;
            Apply();
            // 바뀐 화질로 다시 잴 시간을 준다.
            warmupLeft = sampleWindow;
            Debug.Log($"[AdaptiveQuality] 평균 {fps:0} FPS → 화질 {level}단계로 낮춤");
        }

        private bool CanAdjust => asset != null &&
                                  (Application.platform == RuntimePlatform.WebGLPlayer || (Application.isEditor && runInEditor));

        private void Apply()
        {
            int scaleIndex = Mathf.Clamp(level - MsaaLevels, 0, renderScales.Length - 1);
            asset.renderScale = Mathf.Min(originalScale, scaleIndex == 0 ? originalScale : renderScales[scaleIndex]);
            asset.shadowDistance = level >= MaxLevel ? 0f : originalShadowDistance;
            asset.msaaSampleCount = level == 0 ? originalMsaa : level == 1 ? Mathf.Min(originalMsaa, 2) : 1;
        }

        private void Restore()
        {
            if (asset == null) return;
            asset.renderScale = assetScale;
            asset.msaaSampleCount = assetMsaa;
            asset.shadowDistance = originalShadowDistance;
            level = 0;
        }

        private void OnToggleFps(InputAction.CallbackContext _) => showFps = !showFps;

        private void OnGUI()
        {
            if (!showFps) return;
            fpsStyle ??= new GUIStyle(GUI.skin.label) { fontSize = 18, fontStyle = FontStyle.Bold };
            fpsStyle.normal.textColor = shownFps >= targetFps ? Color.green : Color.red;
            GUI.Label(new Rect(10, 10, 300, 30), $"{shownFps:0} FPS  ·  화질 {level}/{MaxLevel}", fpsStyle);
        }
    }
}
