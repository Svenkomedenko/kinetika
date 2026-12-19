using UnityEngine;

namespace Kinetika.Interaction
{
    /// <summary>
    /// Optional grab point on a <see cref="Grabbable"/>. When a hand grabs within snap distance, the object is
    /// aligned so this transform matches the palm (forward = along the fingers, up = back of the hand).
    /// </summary>
    public sealed class GrabPoint : MonoBehaviour
    {
        [SerializeField] bool primary = true;

        public bool Primary => primary;

        void OnDrawGizmos()
        {
            Transform t = transform;
            Gizmos.color = primary ? new Color(1f, 0.48f, 0.1f) : new Color(0.1f, 0.89f, 0.82f);
            Gizmos.DrawWireSphere(t.position, 0.02f);
            Gizmos.DrawLine(t.position, t.position + t.forward * 0.06f);
            Gizmos.color = Color.green;
            Gizmos.DrawLine(t.position, t.position + t.up * 0.04f);
        }
    }
}
