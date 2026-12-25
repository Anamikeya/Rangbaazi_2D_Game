using Rangbaazi.Sim.FixedMath;

namespace Rangbaazi.Sim;

public enum FighterAction : byte
{
    Idle,

    /// <summary>Performing <see cref="Fighter.Move"/>.</summary>
    Attack,

    /// <summary>Dodging: can't be hit for the first frames, and parries a hit in the very first ones.</summary>
    Dodge,

    /// <summary>Knocked back by a hit; can't act until <see cref="Fighter.HitstunFrames"/> runs out.</summary>
    Hitstun,

    /// <summary>Parried: stunned in place, no knockback, for <see cref="Fighter.HitstunFrames"/>.</summary>
    Stunned,

    Respawning,
    Eliminated,

    // Special powers v1, added last so the older numbers keep their values.

    /// <summary>A strongman's grab: <see cref="Fighter.GrabPhase"/> says which stage (reach, lift, carry, throw).</summary>
    Grab,

    /// <summary>In a strongman's hands (<see cref="Fighter.HeldBy"/>): no movement of their own, only mashing.</summary>
    Held,
}

/// <summary>
/// One fighter's rollback state. A plain value type: copying it copies everything,
/// which keeps save/load state cheap for the netcode layer.
/// </summary>
public struct Fighter
{
    public FixVec2 Position;   // feet, y-up
    public FixVec2 Velocity;
    public int Facing;         // +1 right, -1 left
    public bool Grounded;
    public int AirJumpsLeft;
    public int Josh;           // knockback percent, 0..300 (GDD B2)
    public int Stocks;
    public FighterAction Action;
    public MoveId Move;        // the move being performed while Action is Attack
    public int ActionFrame;    // frames since the current action started
    public int HitstunFrames;  // frames left in Hitstun or Stunned
    public bool AttackConnected;
    public Buttons PreviousButtons;

    /// <summary>Frames left frozen in hit-stop. Nothing about the fighter changes until it reaches 0.</summary>
    public int HitStop;

    /// <summary>
    /// The current hit-stop comes from a hit this fighter took (knocked back, or soaked by armor),
    /// rather than from its own attack landing or a parry. Cleared when the freeze ends.
    /// </summary>
    public bool FrozenByHit;

    /// <summary>Frames until the next dodge is allowed.</summary>
    public int DodgeCooldown;

    /// <summary>The air dodge is spent until the fighter lands or is hit.</summary>
    public bool AirDodgeUsed;

    /// <summary>The recovery move (up heavy) is spent until the fighter lands or is hit.</summary>
    public bool RecoveryUsed;

    /// <summary>This stock's Guts has been triggered (GDD B2: once per stock).</summary>
    public bool GutsUsed;

    /// <summary>Frames left before Guts pays out; 0 when no Guts is pending.</summary>
    public int GutsTimer;

    /// <summary>Frames of Guts armor left: hits still add Josh but cause no knockback or hitstun.</summary>
    public int ArmorFrames;

    /// <summary>Ring-outs credited to this fighter (the timed match's score).</summary>
    public int Kos;

    /// <summary>Times this fighter has left the blast zone.</summary>
    public int Falls;

    /// <summary>1 + the index of the fighter who hit this one last, or 0; for KO credit.</summary>
    public int LastHitBy;

    /// <summary>Frames left in which a ring-out still credits <see cref="LastHitBy"/>.</summary>
    public int LastHitTimer;

    /// <summary>Hidden second wind: incoming damage absorbed before Josh rises (never shown).</summary>
    public int Shield;

    /// <summary>The weapon in hand (kept when hit; see Weapons.cs), and its ammo or durability.</summary>
    public WeaponId Weapon;
    public int WeaponSupply;

    /// <summary>
    /// Shots fired in this hold of a repeating weapon (its spread pattern), and the hit streak on
    /// one target of a weapon whose sweet spot is a streak.
    /// </summary>
    public int BurstShots;
    public int Streak;
    public int StreakTarget;   // 1 + the fighter the streak is on, or 0

    /// <summary>
    /// The last hit this fighter took: the weapon it came from (None for fists and hazards) and
    /// whether it was a sweet spot. HitCount goes up on every hit, so a renderer can tell a new
    /// hit from the last one. Also used to credit a KO to the weapon that caused it.
    /// </summary>
    public WeaponId LastHitWeapon;
    public bool LastHitSweet;
    public int HitCount;

    /// <summary>The second hit of a fist flurry, queued to start when the first one ends; or None.</summary>
    public MoveId FlurryNext;

    // Statuses (combat spec v0.4, section 3.1). In the state and on the wire from batch 1; they stay
    // 0 until batch 3 gives them behaviour. Cleared on a spawn and on a KO.

    /// <summary>Frames of slow left; also the chill that builds towards a freeze.</summary>
    public int SlowFrames;

    /// <summary>Frames rooted.</summary>
    public int RootFrames;

    /// <summary>Frames of poison or burn left, 1 + the fighter credited with it (or 0), and the weapon it is recorded under.</summary>
    public int DotFrames;
    public int DotBy;
    public int DotWeapon;

    /// <summary>Frames marked.</summary>
    public int MarkFrames;

    /// <summary>Frames in which a stun, slip, root or freeze can't take hold.</summary>
    public int StunImmune;

    /// <summary>The weapon whose hold (root, stun, slip, freeze) the fighter is in now, or 0.</summary>
    public int StunWeapon;

    /// <summary>Frames left with a bucket over the head (the Balti), and 1 + who put it on (or 0).</summary>
    public int BucketFrames;
    public int BucketBy;

    /// <summary>
    /// Stuck to someone or something (owner pass v2, batch 4): frames left (above 0), or, below 0,
    /// frames left in which nothing can stick (counting up to 0); the weapon that stuck them (its
    /// row's effect says how: <c>tie</c> the Badminton shuttle, <c>glue</c> the Glue Gun, or the
    /// Bowling Ball's <c>ride</c>); and what to: 1 + the fighter they are glued to (or who tied
    /// them), or -(1 + the prop slot) of the ball they ride, or 0.
    /// </summary>
    public int StuckFrames;
    public int StuckWeapon;
    public int StuckTo;

    // The special power (docs/design/special-powers-v1.md, section 1.8): a strongman's grab, lift,
    // carry and throw. Cleared on a spawn and on a KO; a pair's links are also cleared by the grab pass.

    /// <summary>Frames until the power can be used again.</summary>
    public int PowerCooldown;

    /// <summary><see cref="Sim.GrabPhase"/>: 0 none, 1 reach, 2 lift, 3 carry, 4 throw (while the action is Grab).</summary>
    public int GrabPhase;

    /// <summary>1 + the fighter in this one's hands, or 0.</summary>
    public int Holding;

    /// <summary>1 + the fighter holding this one, or 0.</summary>
    public int HeldBy;

    /// <summary>On the held fighter: frames left before they break free.</summary>
    public int GripFrames;

    /// <summary>Frames in which this fighter cannot be grabbed.</summary>
    public int GrabImmune;

    /// <summary>1 + who threw them, while the throw's hitstun lasts (for the picture); 0 after, or on any other hit.</summary>
    public int ThrownBy;

    public readonly bool IsActive => Action != FighterAction.Respawning && Action != FighterAction.Eliminated;

    internal readonly void AddTo(ref StateHasher h)
    {
        h.Add(Position.X.Raw);
        h.Add(Position.Y.Raw);
        h.Add(Velocity.X.Raw);
        h.Add(Velocity.Y.Raw);
        h.Add(Facing);
        h.Add(Grounded);
        h.Add(AirJumpsLeft);
        h.Add(Josh);
        h.Add(Stocks);
        h.Add((int)Action);
        h.Add((int)Move);
        h.Add(ActionFrame);
        h.Add(HitstunFrames);
        h.Add(AttackConnected);
        h.Add((int)PreviousButtons);
        h.Add(HitStop);
        h.Add(FrozenByHit);
        h.Add(DodgeCooldown);
        h.Add(AirDodgeUsed);
        h.Add(RecoveryUsed);
        h.Add(GutsUsed);
        h.Add(GutsTimer);
        h.Add(ArmorFrames);
        h.Add(Kos);
        h.Add(Falls);
        h.Add(LastHitBy);
        h.Add(LastHitTimer);
        h.Add(Shield);
        h.Add((int)Weapon);
        h.Add(WeaponSupply);
        h.Add(BurstShots);
        h.Add(Streak);
        h.Add(StreakTarget);
        h.Add((int)FlurryNext);
        h.Add((int)LastHitWeapon);
        h.Add(LastHitSweet);
        h.Add(HitCount);
        h.Add(SlowFrames);
        h.Add(RootFrames);
        h.Add(DotFrames);
        h.Add(DotBy);
        h.Add(DotWeapon);
        h.Add(MarkFrames);
        h.Add(StunImmune);
        h.Add(StunWeapon);
        h.Add(BucketFrames);
        h.Add(BucketBy);
        h.Add(StuckFrames);
        h.Add(StuckWeapon);
        h.Add(StuckTo);
        h.Add(PowerCooldown);
        h.Add(GrabPhase);
        h.Add(Holding);
        h.Add(HeldBy);
        h.Add(GripFrames);
        h.Add(GrabImmune);
        h.Add(ThrownBy);
    }

    /// <summary>Clears every status: on a spawn, and when the fighter is knocked out.</summary>
    internal void ClearStatuses()
    {
        SlowFrames = 0;
        RootFrames = 0;
        DotFrames = 0;
        DotBy = 0;
        DotWeapon = 0;
        MarkFrames = 0;
        StunImmune = 0;
        StunWeapon = 0;
        BucketFrames = 0;
        BucketBy = 0;
        StuckFrames = 0;
        StuckWeapon = 0;
        StuckTo = 0;
        PowerCooldown = 0;
        GrabPhase = 0;
        Holding = 0;
        HeldBy = 0;
        GripFrames = 0;
        GrabImmune = 0;
        ThrownBy = 0;
    }
}
