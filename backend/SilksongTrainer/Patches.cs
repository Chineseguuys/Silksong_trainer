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
