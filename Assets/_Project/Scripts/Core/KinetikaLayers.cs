using UnityEngine;

namespace Kinetika.Core
{
    /// <summary>
    /// Project physics layers. The editor setup writes them into user layers 8+ in this order;
    /// the collision matrix is applied at runtime by <see cref="KinetikaBootstrap"/>.
    /// </summary>
    public static class KinetikaLayers
    {
        public const string Environment = "Environment";
        public const string PlayerBody = "PlayerBody";
        public const string PlayerHand = "PlayerHand";
        public const string Held = "Held";
        public const string Props = "Props";
        public const string Enemy = "Enemy";
        public const string EnemyRagdoll = "EnemyRagdoll";
        public const string Projectile = "Projectile";
        public const string Trigger = "Trigger";

        public const int FirstUserLayer = 8;

        public static readonly string[] UserLayers =
        {
            Environment, PlayerBody, PlayerHand, Held, Props, Enemy, EnemyRagdoll, Projectile, Trigger
        };

        /// <summary>Layer index by name, or -1 (with a warning) if the layer is not defined.</summary>
        public static int Get(string layerName)
        {
            int layer = LayerMask.NameToLayer(layerName);
            if (layer < 0)
            {
                Debug.LogWarning($"[Kinetika] Layer '{layerName}' is not defined. Run Kinetika/Setup/2. Configure project for Quest.");
            }
            return layer;
        }

        public static void ApplyCollisionMatrix()
        {
            Ignore(PlayerHand, PlayerBody);
            Ignore(Held, PlayerBody);
            Ignore(Projectile, Projectile);
            Ignore(Trigger, Trigger);
        }

        static void Ignore(string a, string b)
        {
            int la = LayerMask.NameToLayer(a);
            int lb = LayerMask.NameToLayer(b);
            if (la >= 0 && lb >= 0)
            {
                UnityEngine.Physics.IgnoreLayerCollision(la, lb, true);
            }
        }
    }
}
