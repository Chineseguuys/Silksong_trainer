using UnityEngine;

namespace SilksongTrainer;

/// <summary>
/// Trainer state. Tick() is called once per frame from the plugin and pushes the
/// enabled cheats into the game's own cheat hooks where possible.
/// </summary>
public static class Cheats
{
    public static bool GodMode;
    public static bool PreventDeath;
    public static bool InfiniteHealth;
    public static bool InfiniteSilk;
    public static bool OneHitKill;
    public static bool InfiniteAirJump;
    public static bool SilkDrainDisabled;
    public static bool QuickHeal;

    public static float GameSpeed = 1.0f;
    public static int NeedleDamageBonus;

    /// <summary>Percent of silk gained per needle hit (100 = vanilla).</summary>
    public static int SilkGainPercent = 100;

    /// <summary>Fractional silk carry so 150% averages exactly 1.5 per hit.</summary>
    internal static double SilkGainCarry;

    private static float _appliedSpeed = 1.0f;

    public static void Tick()
    {
        // The game ships a CheatManager with working invincibility / insta-kill
        // switches even though its debug menu is disabled in retail builds.
        CheatManager.Invincibility = GodMode
            ? CheatManager.InvincibilityStates.FullInvincible
            : (PreventDeath || InfiniteHealth
                ? CheatManager.InvincibilityStates.PreventDeath
                : CheatManager.InvincibilityStates.Off);

        CheatManager.NailDamage = OneHitKill
            ? CheatManager.NailDamageStates.InstaKill
            : CheatManager.NailDamageStates.Normal;

        CheatManager.IsSilkDrainDisabled = SilkDrainDisabled;
        CheatManager.isQuickHealEnabled = QuickHeal;

        if (PlayerData.HasInstance)
        {
            var pd = PlayerData.instance;
            if (pd != null)
            {
                pd.infiniteAirJump = InfiniteAirJump;

                if (InfiniteHealth && pd.health > 0 && pd.health < pd.maxHealth)
                {
                    pd.health = pd.maxHealth;
                }

                if (InfiniteSilk)
                {
                    int max = pd.CurrentSilkMax;
                    if (pd.silk < max)
                    {
                        pd.silk = max;
                    }
                }
            }
        }

        ApplyGameSpeed();
    }

    public static void ResetTransient()
    {
        CheatManager.Invincibility = CheatManager.InvincibilityStates.Off;
        CheatManager.NailDamage = CheatManager.NailDamageStates.Normal;
        CheatManager.IsSilkDrainDisabled = false;
        GameSpeed = 1.0f;
        NeedleDamageBonus = 0;
        SilkGainPercent = 100;
        SilkGainCarry = 0;
        _appliedSpeed = 1.0f;
        Time.timeScale = 1.0f;
    }

    private static void ApplyGameSpeed()
    {
        if (Mathf.Abs(GameSpeed - 1.0f) > 0.001f)
        {
            // Do not fight the pause screen: the game uses timeScale == 0 there.
            if (Time.timeScale > 0.001f)
            {
                Time.timeScale = GameSpeed;
                _appliedSpeed = GameSpeed;
            }

            return;
        }

        if (Mathf.Abs(_appliedSpeed - 1.0f) > 0.001f && Time.timeScale > 0.001f)
        {
            Time.timeScale = 1.0f;
            _appliedSpeed = 1.0f;
        }
    }
}
