using CookieClicker.Core;
using CookieClicker.Decor;
using CookieClicker.Gameplay;
using UnityEngine;
using UnityEngine.UI;

namespace CookieClicker.View
{
    /// <summary>구경하기 화면의 UI. 보유량, 바라보는 건물 정보, 산소 게이지, 상황별 조작 안내를 보여 준다.</summary>
    public class ExploreHudView : MonoBehaviour
    {
        [SerializeField] private CookieGame game;
        [SerializeField] private Camera playerCamera;
        [SerializeField] private Text currencyText;
        [SerializeField] private Text lookInfoText;
        [SerializeField] private float lookDistance = 40f;

        [Header("수영")]
        [SerializeField] private FirstPersonController player;
        [SerializeField] private PlayerBreath breath;
        [SerializeField] private GameObject breathRoot;
        [SerializeField] private Image breathFill;
        [SerializeField] private Text alertText;
        [SerializeField] private Text hintText;
        [SerializeField, TextArea] private string walkHint = "WASD 이동 · Shift 달리기 · Space 점프 · 클릭 주먹 · V 시점 · B 꾸미기 · Esc 돌아가기";
        [SerializeField, TextArea] private string swimHint = "바라보는 방향으로 헤엄 · Space 위로 · C 잠수 · Shift 빠르게 · Esc 돌아가기";
        [SerializeField, TextArea] private string walkHintEn = "WASD Move · Shift Run · Space Jump · Click Punch · V View · B Decorate · Esc Back";
        [SerializeField, TextArea] private string swimHintEn = "Swim where you look · Space Up · C Dive · Shift Faster · Esc Back";
        [Header("꾸미기")]
        [SerializeField] private DecorBuilder decor;
        [SerializeField, TextArea] private string decorHint = "좌클릭 놓기 · 우클릭 회수 · R 돌리기 · 휠 고르기 · Tab 분류 · C 색 · G 칠하기 · B 끝내기";
        [SerializeField, TextArea] private string decorHintEn = "LMB Place · RMB Remove · R Rotate · Wheel Select · Tab Category · C Color · G Paint · B Done";
        [Header("웹 조작 (우클릭 드래그 시점) 안내")]
        [SerializeField, TextArea] private string walkHintDrag = "WASD 이동 · Shift 달리기 · Space 점프 · 우클릭 끌기 시점 · 휠 확대 · 클릭 주먹 · B 꾸미기";
        [SerializeField, TextArea] private string swimHintDrag = "바라보는 방향으로 헤엄 · Space 위로 · C 잠수 · Shift 빠르게 · 우클릭 끌기 시점";
        [SerializeField, TextArea] private string walkHintDragEn = "WASD Move · Shift Run · Space Jump · Right-drag Look · Wheel Zoom · Click Punch · B Decorate";
        [SerializeField, TextArea] private string swimHintDragEn = "Swim where you look · Space Up · C Dive · Shift Faster · Right-drag Look";
        [SerializeField, TextArea] private string decorHintDrag = "좌클릭 놓기 · 우클릭 회수 · 우클릭 끌기 시점 · R 돌리기 · 휠 고르기 · Tab 분류 · C 색 · G 칠하기 · B 끝내기";
        [SerializeField, TextArea] private string decorHintDragEn = "LMB Place · RMB Remove · Right-drag Look · R Rotate · Wheel Select · Tab Category · C Color · G Paint · B Done";
        [SerializeField] private Color backNormalColor = new Color(1f, 0.96f, 0.88f);
        [SerializeField] private Color backHoverColor = new Color(1f, 0.82f, 0.3f);

        [SerializeField] private Color breathColor = new Color(0.55f, 0.85f, 1f);
        [SerializeField] private Color breathLowColor = new Color(1f, 0.4f, 0.35f);

        private float labelTimer;
        private BuildingPlot lastLooked;
        private int lastLookedCount = -1;
        private ExploreModeController exploreMode;
        private GameObject backButton;
        private Text backLabel;

        private void Awake()
        {
            if (!ExploreInput.DragToLook) return;
            // 웹에서는 커서가 가리키는 곳을 조준하므로 화면 가운데 점은 필요 없다.
            var crosshair = transform.Find("Crosshair");
            if (crosshair != null) crosshair.gameObject.SetActive(false);
            exploreMode = FindAnyObjectByType<ExploreModeController>(FindObjectsInactive.Include);
            if (exploreMode != null) backButton = CreateBackButton();
        }

        /// <summary>
        /// 웹: 오른쪽 위 "돌아가기" 버튼. 마우스를 잠그지 않으니 바로 누를 수 있다 (Esc도 그대로 된다).
        /// 씬을 다시 만들지 않도록 여기서 만든다. 다른 버튼처럼 배경 없이 글씨만, 올리면 노랗게.
        /// </summary>
        private GameObject CreateBackButton()
        {
            var go = new GameObject("BackButton", typeof(RectTransform), typeof(Image), typeof(Button));
            var rect = (RectTransform)go.transform;
            rect.SetParent(transform, false);
            rect.anchorMin = rect.anchorMax = rect.pivot = new Vector2(1f, 1f);
            rect.anchoredPosition = new Vector2(-24f, -14f);
            rect.sizeDelta = new Vector2(190f, 64f);
            // 누를 수 있는 영역만 있고 보이지는 않는 배경
            var hitArea = go.GetComponent<Image>();
            hitArea.color = new Color(0f, 0f, 0f, 0f);

            var labelGo = new GameObject("Label", typeof(RectTransform), typeof(Text));
            var labelRect = (RectTransform)labelGo.transform;
            labelRect.SetParent(rect, false);
            labelRect.anchorMin = Vector2.zero;
            labelRect.anchorMax = Vector2.one;
            labelRect.offsetMin = labelRect.offsetMax = Vector2.zero;
            var label = labelGo.GetComponent<Text>();
            label.font = currencyText.font;
            label.fontSize = 32;
            label.fontStyle = FontStyle.Bold;
            label.alignment = TextAnchor.MiddleRight;
            label.color = Color.white;
            label.raycastTarget = false;
            backLabel = label;
            var sourceOutline = currencyText.GetComponent<Outline>();
            if (sourceOutline != null)
            {
                var outline = labelGo.AddComponent<Outline>();
                outline.effectColor = sourceOutline.effectColor;
                outline.effectDistance = sourceOutline.effectDistance;
            }

            var button = go.GetComponent<Button>();
            button.targetGraphic = label;
            var colors = button.colors;
            colors.normalColor = backNormalColor;
            colors.highlightedColor = backHoverColor;
            colors.selectedColor = backNormalColor;
            colors.pressedColor = backHoverColor * 0.85f;
            button.colors = colors;
            button.onClick.AddListener(() => exploreMode.Exit());
            return go;
        }

        private void Update()
        {
            // 글자는 0.1초마다만 새로 만든다 (매 프레임 문자열을 만들면 웹에서 메모리 정리 때문에 가끔 끊긴다).
            labelTimer -= Time.unscaledDeltaTime;
            if (labelTimer <= 0f)
            {
                labelTimer = 0.1f;
                currencyText.text =
                    $"{NumberFormatter.Format(game.State.Cookies)} {game.Config.CurrencyName}   {Loc.T("초당", "per second:")} {NumberFormatter.Format(game.CookiesPerSecond, true)}";
                if (backLabel != null) backLabel.text = Loc.T("돌아가기", "Back");
            }

            BuildingPlot looked = null;
            if (!IsUnderwater()) TryGetLookedPlot(out looked);
            int lookedCount = looked != null ? looked.Count : -1;
            if (looked != lastLooked || lookedCount != lastLookedCount)
            {
                lastLooked = looked;
                lastLookedCount = lookedCount;
                lookInfoText.text = looked != null
                    ? $"{looked.Building.DisplayName} x{looked.Count}\n<size=20>{looked.Building.Description}</size>"
                    : string.Empty;
            }

            UpdateSwimUI();
            // 팝업·꾸미기 중에는 Esc가 그걸 닫는 데 쓰이므로 돌아가기 버튼도 숨긴다.
            if (backButton != null && backButton.activeSelf == exploreMode.ExitBlocked) backButton.SetActive(!exploreMode.ExitBlocked);
        }

        private bool IsUnderwater() => player != null && player.IsHeadUnderwater;

        private void UpdateSwimUI()
        {
            if (player == null) return;

            bool drag = ExploreInput.DragToLook;
            string hint = player.IsSwimming ? (drag ? Loc.T(swimHintDrag, swimHintDragEn) : Loc.T(swimHint, swimHintEn))
                : decor != null && decor.IsBuilding ? (drag ? Loc.T(decorHintDrag, decorHintDragEn) : Loc.T(decorHint, decorHintEn))
                : drag ? Loc.T(walkHintDrag, walkHintDragEn) : Loc.T(walkHint, walkHintEn);
            if (hintText != null && hintText.text != hint) hintText.text = hint;

            if (breath == null) return;
            // 산소 게이지는 물속에 있거나 아직 다 차지 않았을 때만 보인다.
            bool showBreath = player.IsHeadUnderwater || breath.Breath01 < 0.999f;
            if (breathRoot.activeSelf != showBreath) breathRoot.SetActive(showBreath);
            breathFill.fillAmount = breath.Breath01;
            breathFill.color = breath.Breath01 < 0.25f
                ? Color.Lerp(breathLowColor, breathColor, Mathf.PingPong(Time.time * 4f, 1f))
                : breathColor;

            if (alertText != null) alertText.text = breath.IsOutOfBreath ? Loc.T("숨 막혀! 수면으로!", "Out of air! Swim up!") : string.Empty;
        }

        private bool TryGetLookedPlot(out BuildingPlot plot)
        {
            plot = null;
            var ray = ExploreInput.AimRay(playerCamera, player != null ? player.CameraPivot : null);
            if (!Physics.Raycast(ray, out var hit, lookDistance, ~0, QueryTriggerInteraction.Ignore)) return false;
            plot = hit.collider.GetComponentInParent<BuildingPlot>();
            return plot != null;
        }
    }
}
