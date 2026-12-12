using System;
using UnityEngine;

namespace SilksongTrainer;

/// <summary>
/// Forces the HUD mask / spool widgets to redraw after max health or max silk
/// was changed. The health FSM does not watch maxHealth while the HUD is idle.
/// </summary>
public static class HudRefresh
{
    public static void Masks()
    {
        try
        {
            var cams = GameCameras.instance;
            if (cams == null || cams.hudCanvasSlideOut == null)
            {
                return;
            }

            Transform hudCanvas = cams.hudCanvasSlideOut.transform;
            GameObject health = null;
            for (int i = 0; i < hudCanvas.childCount; i++)
            {
                GameObject child = hudCanvas.GetChild(i).gameObject;
                if (child.name == "Health")
                {
                    health = child;
                    break;
                }
            }

            if (health == null)
            {
                return;
            }

            var lowHealth = health.LocateMyFSM("Low Health FX");
            if (lowHealth != null)
            {
                var health1 = lowHealth.FsmVariables.FindFsmGameObject("Health 1");
                var initialPos = lowHealth.FsmVariables.FindFsmVector3("H1 Initial Pos");
                if (health1 != null && health1.Value != null && initialPos != null)
                {
                    health1.Value.transform.localPosition = initialPos.Value;
                }

                lowHealth.SetState("Check Health");
            }

            foreach (PlayMakerFSM fsm in health.GetComponentsInChildren<PlayMakerFSM>())
            {
                if (fsm.FsmName != "health_display")
                {
                    continue;
                }

                if (fsm.gameObject.activeSelf)
                {
                    fsm.Fsm.OnEnable();
                }
                else
                {
                    fsm.gameObject.SetActive(true);
                }

                var initialised = fsm.FsmVariables.FindFsmBool("Initialised");
                if (initialised != null)
                {
                    initialised.Value = true;
                }

                var skipWait = fsm.FsmVariables.FindFsmBool("Skip HUD Frame Wait");
                if (skipWait != null)
                {
                    skipWait.Value = true;
                }

                fsm.SetState("Check Max HP");
            }
        }
        catch (Exception e)
        {
            TrainerPlugin.Log?.LogWarning("Mask HUD refresh failed: " + e.Message);
        }
    }

    public static void Silk()
    {
        try
        {
            var cams = GameCameras.instance;
            if (cams?.silkSpool != null)
            {
                cams.silkSpool.DrawSpool();
            }
        }
        catch (Exception e)
        {
            TrainerPlugin.Log?.LogWarning("Silk HUD refresh failed: " + e.Message);
        }
    }
}
