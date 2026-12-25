using Rangbaazi.Sim.FixedMath;

namespace Rangbaazi.Sim;

/// <summary>A fighter's special power (<see cref="MatchRules.Powers"/>). The values match client/sim/powers.gd.</summary>
public static class Power
{
    public const int None = 0;

    /// <summary>Veer: throws flat and fast.</summary>
    public const int Press = 1;

    /// <summary>Dewashish: throws on a high arc.</summary>
    public const int Hammer = 2;

    public const int Count = 3;
}

/// <summary><see cref="Fighter.GrabPhase"/>, while the action is <see cref="FighterAction.Grab"/>.</summary>
public static class GrabPhase
{
    public const int None = 0;
    public const int Reach = 1;
    public const int Lift = 2;
    public const int Carry = 3;
    public const int Throw = 4;
}

/// <summary>
/// The special powers (docs/design/special-powers-v1.md): which fighter has one, and the numbers of
/// the first, the strongmen's grab, lift, carry and throw. The rules are in SimulationPowers.cs.
/// </summary>
public static class Powers
{
    public const int ReachFrames = 36;      // the reach, a miss included
    public const int GrabFrom = 10;         // the grab box is out on frames 10 and 11
    public const int GrabUntil = 12;
    public const int LiftFrames = 20;
    public const int ThrowFrames = 34;
    public const int ReleaseFrame = 12;     // the held fighter leaves the hands on this frame of the throw
    public const int CooldownFrames = 180;  // 3 s, from the end of every grab, hit or miss
    public const int ConnectHitStop = 4;
    public const int GripFrames = 90;       // the grip lasts this plus the held fighter's Josh
    public const int MashFrames = 12;       // each fresh press in the carry takes this off it
    public const int BreakStunFrames = 24;  // the thrower's stun when the held fighter breaks free
    public const int GrabImmuneFrames = 90; // nobody grabs a fighter this soon after they left someone's hands
    public const int CarryPercent = 60;     // the carry's walk, in percent of the run speed

    /// <summary>The grab box, from the thrower's feet, x forward.</summary>
    public static readonly Fix BoxNear = Fix.FromRatio(1, 5);
    public static readonly Fix BoxFar = Fix.FromRatio(13, 10);
    public static readonly Fix BoxBottom = Fix.FromRatio(1, 5);
    public static readonly Fix BoxTop = Fix.FromRatio(8, 5);

    /// <summary>Where the held fighter's feet are: ahead of the thrower's feet at the connect, then overhead.</summary>
    public static readonly Fix HoldAhead = Fix.FromRatio(3, 2);
    public static readonly Fix HoldUp = Fix.FromRatio(13, 5);
    public static readonly Fix BreakHop = Fix.FromRatio(3, 20);

    /// <summary>A held or released fighter is never placed closer than this to the blast zone's sides or top.</summary>
    public static readonly Fix EdgeRoom = Fix.Half;

    // Each throw's numbers, by power (index 0 is no power).
    public static readonly int[] ThrowDamage = { 0, 8, 12 };
    public static readonly Fix[] ThrowBase = { Fix.Zero, Fix.FromRatio(7, 100), Fix.FromRatio(3, 25) };
    public static readonly Fix[] ThrowGrowth = { Fix.Zero, Fix.FromRatio(52, 10000), Fix.FromRatio(55, 10000) };
    public static readonly Fix[] ThrowX = { Fix.Zero, Fix.FromRatio(9659, 10000), Fix.FromRatio(4226, 10000) }; // 15 and 65 degrees
    public static readonly Fix[] ThrowY = { Fix.Zero, Fix.FromRatio(2588, 10000), Fix.FromRatio(9063, 10000) };

    /// <summary>Hitstun is ThrowStun + Josh / ThrowStunDiv, the Josh after the throw's damage.</summary>
    public static readonly int[] ThrowStun = { 0, 8, 16 };
    public static readonly int[] ThrowStunDiv = { 1, 3, 2 };

    /// <summary>Where the held fighter is let go, from the thrower's feet, before the clamps.</summary>
    public static readonly Fix[] ReleaseAhead = { Fix.Zero, Fix.FromRatio(11, 4), Fix.FromInt(2) };
    public static readonly Fix[] ReleaseUp = { Fix.Zero, Fix.FromRatio(4, 5), Fix.FromRatio(7, 2) };

    /// <summary>A throw's damage as a hit: the grab pass lands it soft, then launches by the numbers above.</summary>
    public static readonly MoveData[] ThrowHit =
    {
        new() { Damage = ThrowDamage[0] }, new() { Damage = ThrowDamage[1] }, new() { Damage = ThrowDamage[2] },
    };

    /// <summary>
    /// The power of a fighter by its id. A mixed fighter ("mix.head.hands.feet.moves.name") has the
    /// power of its moves piece: the special_* clips are part of a fighter's moves.
    /// </summary>
    public static int ForFighter(string? id)
    {
        string moves = id ?? "";
        if (moves.StartsWith("mix.", System.StringComparison.Ordinal))
        {
            string[] bits = moves.Split('.');
            moves = bits.Length == 6 ? bits[4] : "";
        }
        return moves switch
        {
            "veer" => Power.Press,
            "dewashish" => Power.Hammer,
            _ => Power.None,
        };
    }
}
