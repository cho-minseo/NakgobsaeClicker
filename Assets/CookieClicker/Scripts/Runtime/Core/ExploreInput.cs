using UnityEngine;
using UnityEngine.InputSystem;

namespace CookieClicker.Core
{
    /// <summary>
    /// 구경하기 조작 방식. 웹에서는 마우스를 잠그지 않는다: 브라우저가 Esc·창 밖 클릭으로 잠금을 멋대로 풀어 버려서
    /// 시점이 멈추고 Esc가 두 번 먹히는 문제가 생기기 때문이다. 대신 로블록스처럼
    /// 우클릭한 채로 끌면 시점이 돌고, 그냥 마우스만 움직이면 아무 일도 없다. 클릭·꾸미기 조준은 마우스 커서 위치를 쓴다.
    /// PC·앱 빌드는 지금처럼 마우스를 잠그고 화면 가운데로 조준한다.
    /// </summary>
    public static class ExploreInput
    {
        /// <summary>우클릭을 이만큼(픽셀) 넘게 끌면 시점 돌리기, 아니면 우클릭 한 번(회수·내려놓기)으로 본다.</summary>
        private const float DragThreshold = 6f;

        /// <summary>true면 우클릭 드래그로 시점을 돌린다 (웹). false면 마우스를 잠그고 움직임만으로 돌린다 (PC·앱).</summary>
        public static bool DragToLook =>
#if UNITY_WEBGL && !UNITY_EDITOR
            true;
#else
            TestDragToLook;
#endif

        /// <summary>에디터·PC에서 웹 조작을 시험해 볼 때 켠다.</summary>
        public static bool TestDragToLook { get; set; }

        private static int frame = -1;
        private static bool held;
        private static bool dragging;
        private static bool tapped;
        private static float travelled;

        /// <summary>지금 시점을 돌려도 되는지 (웹: 우클릭을 누르고 있을 때만).</summary>
        public static bool LookHeld
        {
            get { Refresh(); return !DragToLook || held; }
        }

        /// <summary>우클릭으로 시점을 돌리는 중 (커서를 숨긴다).</summary>
        public static bool Dragging
        {
            get { Refresh(); return DragToLook && dragging; }
        }

        /// <summary>
        /// 우클릭 한 번 (회수·내려놓기 등). 웹에서는 우클릭이 시점 돌리기와 겹치므로, 끌지 않고 뗐을 때만 누른 것으로 친다.
        /// </summary>
        public static bool RightClicked(InputAction action)
        {
            if (!DragToLook) return action.WasPressedThisFrame();
            Refresh();
            return tapped;
        }

        /// <summary>
        /// 조준 광선. 웹에서는 마우스 커서가 가리키는 곳, 아니면 화면 가운데.
        /// 3인칭에서 커서로 조준하면 캐릭터 몸에 먼저 맞으므로, 시점 축(pivot)까지는 건너뛰고 쏜다.
        /// </summary>
        public static Ray AimRay(Camera camera, Transform pivot)
        {
            var t = camera.transform;
            var mouse = Mouse.current;
            if (!DragToLook || mouse == null) return new Ray(t.position, t.forward);
            var ray = camera.ScreenPointToRay(mouse.position.ReadValue());
            float skip = pivot != null ? Vector3.Dot(pivot.position - ray.origin, ray.direction) : 0f;
            if (skip > 0f) ray.origin += ray.direction * skip;
            return ray;
        }

        /// <summary>한 프레임에 한 번만 우클릭 상태를 갱신한다 (누가 먼저 물어보든 같은 답).</summary>
        private static void Refresh()
        {
            if (frame == Time.frameCount) return;
            frame = Time.frameCount;
            tapped = false;
            var mouse = Mouse.current;
            if (mouse == null)
            {
                held = dragging = false;
                return;
            }

            var right = mouse.rightButton;
            if (right.wasPressedThisFrame)
            {
                held = true;
                dragging = false;
                travelled = 0f;
            }
            if (held)
            {
                travelled += mouse.delta.ReadValue().magnitude;
                if (travelled > DragThreshold) dragging = true;
                if (right.wasReleasedThisFrame || !right.isPressed)
                {
                    // 구경하기 밖에서 이미 뗀 것은 클릭으로 치지 않는다 (다시 들어왔을 때 저절로 회수·내려놓기 되는 것 방지).
                    tapped = right.wasReleasedThisFrame && !dragging;
                    held = dragging = false;
                }
            }
        }
    }
}
