using MobileGrassField.Input;
using UnityEngine;

namespace MobileGrassField.Movement
{
    /// <summary>
    /// Controlador leve de exploração na planície.
    /// Não possui malha 3D de personagem nem animações; serve como base limpa para evoluir o projeto.
    /// </summary>
    public sealed class PlainExplorerController : MonoBehaviour
    {
        [Header("Entradas")]
        [SerializeField] private MonoBehaviour movementInputSource;
        [SerializeField] private TouchLookArea touchLookArea;

        [Header("Câmera")]
        [SerializeField] private Transform cameraPivot;
        [SerializeField] private float eyeHeight = 1.75f;
        [SerializeField] private float minPitch = -25f;
        [SerializeField] private float maxPitch = 45f;
        [SerializeField] private float initialPitch = 10f;

        [Header("Movimentação")]
        [SerializeField, Min(0.5f)] private float moveSpeed = 6.5f;
        [SerializeField, Min(1f)] private float acceleration = 12f;
        [SerializeField, Min(1f)] private float deceleration = 14f;

        [Header("Limites da Planície")]
        [SerializeField, Min(5f)] private float plainHalfExtent = 46f;

        private IMovementInputProvider _inputProvider;
        private Vector3 _currentVelocity;
        private float _yaw;
        private float _pitch;

        private void Awake()
        {
            CacheInputProvider();
            _yaw = transform.eulerAngles.y;
            _pitch = Mathf.Clamp(initialPitch, minPitch, maxPitch);
            ApplyCameraOrientation();
        }

        public void Configure(
            MonoBehaviour inputSource,
            TouchLookArea lookArea,
            Transform pivot,
            float halfExtent)
        {
            movementInputSource = inputSource;
            touchLookArea = lookArea;
            cameraPivot = pivot;
            plainHalfExtent = halfExtent;

            CacheInputProvider();
            ApplyCameraOrientation();
        }

        private void CacheInputProvider()
        {
            _inputProvider = movementInputSource as IMovementInputProvider;
        }

        private void Update()
        {
            float dt = Time.deltaTime;
            UpdateLook();
            UpdateMovement(dt);
        }

        private void UpdateLook()
        {
            if (touchLookArea == null)
            {
                return;
            }

            Vector2 lookDelta = touchLookArea.ConsumeLookDelta();
            if (lookDelta.sqrMagnitude <= 0.00001f)
            {
                return;
            }

            _yaw += lookDelta.x;
            _pitch = Mathf.Clamp(_pitch - lookDelta.y, minPitch, maxPitch);
            ApplyCameraOrientation();
        }

        private void ApplyCameraOrientation()
        {
            transform.rotation = Quaternion.Euler(0f, _yaw, 0f);

            if (cameraPivot != null)
            {
                cameraPivot.localPosition = new Vector3(0f, eyeHeight, 0f);
                cameraPivot.localRotation = Quaternion.Euler(_pitch, 0f, 0f);
            }
        }

        private void UpdateMovement(float dt)
        {
            Vector2 input = _inputProvider != null ? _inputProvider.MoveInput : Vector2.zero;

            Vector3 forward = transform.forward;
            Vector3 right = transform.right;
            Vector3 desiredDirection = forward * input.y + right * input.x;

            if (desiredDirection.sqrMagnitude > 1f)
            {
                desiredDirection.Normalize();
            }

            Vector3 targetVelocity = desiredDirection * moveSpeed;
            float smoothing = desiredDirection.sqrMagnitude > 0.001f ? acceleration : deceleration;
            _currentVelocity = Vector3.Lerp(_currentVelocity, targetVelocity, 1f - Mathf.Exp(-smoothing * dt));

            Vector3 nextPosition = transform.position + _currentVelocity * dt;
            nextPosition.x = Mathf.Clamp(nextPosition.x, -plainHalfExtent, plainHalfExtent);
            nextPosition.z = Mathf.Clamp(nextPosition.z, -plainHalfExtent, plainHalfExtent);
            nextPosition.y = 0f;

            transform.position = nextPosition;
        }
    }
}
