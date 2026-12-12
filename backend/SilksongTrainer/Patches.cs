using HarmonyLib;

namespace SilksongTrainer;

[HarmonyPatch(typeof(PlayerData), nameof(PlayerData.nailDamage), MethodType.Getter)]
internal static class NailDamageBonusPatch
{
    private static void Postfix(ref int __result)
    {
        if (Cheats.NeedleDamageBonus != 0)
        {
            __result += Cheats.NeedleDamageBonus;
        }
    }
}

[HarmonyPatch(typeof(HeroController), nameof(HeroController.TakeSilk), typeof(int), typeof(SilkSpool.SilkTakeSource))]
internal static class InfiniteSilkPatch
{
    private static void Prefix(ref int amount)
    {
        if (Cheats.InfiniteSilk)
        {
            amount = 0;
        }
    }
}

/// <summary>
/// Scales the silk awarded by a needle hit. Only this path is patched, so pickups,
/// benches and other silk sources are untouched. Fractional silk is carried
/// between hits (150% => +1, +2, +1, +2, ...).
/// </summary>
[HarmonyPatch(typeof(HeroController), nameof(HeroController.SilkGain), typeof(HitInstance))]
internal static class SilkGainMultiplierPatch
{
    private static void Postfix(HeroController __instance, HitInstance hitInstance)
    {
        int percent = Cheats.SilkGainPercent;
        if (percent <= 100)
        {
            return;
        }

        bool gained;
        switch (hitInstance.SilkGeneration)
        {
            case HitSilkGeneration.Full:
                gained = true;
                break;
            case HitSilkGeneration.FirstHit:
                gained = hitInstance.IsFirstHit;
                break;
            default:
                gained = false;
                break;
        }

        if (!gained)
        {
            return;
        }

        PlayerData pd = __instance.playerData;
        if (pd == null || pd.silk >= pd.CurrentSilkMax)
        {
            // Do not burn the carry at full silk.
            return;
        }

        Cheats.SilkGainCarry += percent / 100.0 - 1.0;
        int extra = (int)Cheats.SilkGainCarry;
        if (extra <= 0)
        {
            return;
        }

        Cheats.SilkGainCarry -= extra;
        __instance.AddSilk(extra, heroEffect: false);
    }
}
