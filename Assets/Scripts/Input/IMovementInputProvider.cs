using UnityEngine;

namespace MobileGrassField.Input
{
    /// <summary>
    /// Contrato modular de entrada de movimento.
    /// Permite trocar ou combinar joystick flutuante, controle Bluetooth ou teclado sem alterar a movimentação.
    /// </summary>
    public interface IMovementInputProvider
    {
        Vector2 MoveInput { get; }
        bool IsActive { get; }
    }
}
