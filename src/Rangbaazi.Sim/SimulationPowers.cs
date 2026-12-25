using System;
using Rangbaazi.Sim.FixedMath;

namespace Rangbaazi.Sim;

// Special powers: the strongmen's grab, lift, carry and throw (docs/design/special-powers-v1.md).
// Runs only when some fighter has a power (MatchRules.HasPowers), with or without weapons. The
// thrower's and the held fighter's own frames are UpdateGrab and UpdateHeld; everything between the
// two is the grab pass, Grabs. client/sim/simulation.gd ports this file line for line.
public static partial class Simulation
{
    /// <summary>
    /// A strongman's grab (special powers v1, 1.3), by <see cref="Fighter.GrabPhase"/>. The reach:
    /// steering is locked as in an attack, for <see cref="Powers.ReachFrames"/>; the grab pass puts
    /// the grab box out on its frames 10 and 11. The lift: stands still for
    /// <see cref="Powers.LiftFrames"/>; a press of Throw, Light or Heavy is remembered (in
    /// AttackConnected) and starts the throw the frame the lift ends. The carry: walks at
    /// <see cref="Powers.CarryPercent"/> of the run speed (half that slowed, not at all rooted), can
    /// turn, and throws on a fresh press, turning first to a direction held on that frame. The
    /// throw: stands still for <see cref="Powers.ThrowFrames"/>; the grab pass lets the held fighter
    /// go on frame <see cref="Powers.ReleaseFrame"/>. Returns whether gravity applies (always).
    /// </summary>
    private static bool UpdateGrab(ref Fighter f, Buttons input, Buttons pressed, FighterTuning t)
    {
        f.ActionFrame++;
        bool throwPressed = (pressed & (Buttons.DropWeapon | Buttons.Light | Buttons.Heavy)) != 0;
        Fix walk = Fix.Zero;
        switch (f.GrabPhase)
        {
            case GrabPhase.Reach:
                if (f.ActionFrame >= Powers.ReachFrames) EndGrab(ref f); // a miss
                break;
            case GrabPhase.Lift:
                if (throwPressed) f.AttackConnected = true;
                if (f.ActionFrame >= Powers.LiftFrames)
                {
                    f.GrabPhase = GrabPhase.Carry;
                    f.ActionFrame = 0;
                    if (f.AttackConnected) StartThrow(ref f, input);
                }
                break;
            case GrabPhase.Carry:
                if (throwPressed) StartThrow(ref f, input);
                else
                {
                    int dir = Horizontal(input);
                    if (f.BucketFrames > 0) dir = -dir; // a bucket over the head: left and right swapped
                    if (dir != 0) f.Facing = dir;
                    walk = dir * (t.RunSpeed * Powers.CarryPercent / 100);
                    if (f.SlowFrames > 0) walk = walk / 2;
                    if (f.RootFrames > 0) walk = Fix.Zero;
                }
                break;
            case GrabPhase.Throw:
                if (f.ActionFrame >= Powers.ThrowFrames) EndGrab(ref f);
                break;
        }
        if (f.Grounded) f.Velocity.X = Fix.MoveToward(f.Velocity.X, walk, t.GroundAccel);
        return true;
    }

    /// <summary>The throw starts: the thrower turns to a direction held on this frame, then stands still.</summary>
    private static void StartThrow(ref Fighter f, Buttons input)
    {
        int dir = Horizontal(input);
        if (f.BucketFrames > 0) dir = -dir;
        if (dir != 0) f.Facing = dir;
        f.GrabPhase = GrabPhase.Throw;
        f.ActionFrame = 0;
        f.AttackConnected = false;
    }

    /// <summary>
    /// A grab is over, however it ended: the cooldown starts. The fighter's action is left alone (it
    /// may be in hitstun, or stunned).
    /// </summary>
    private static void GrabOver(ref Fighter f)
    {
        f.GrabPhase = GrabPhase.None;
        f.AttackConnected = false;
        f.PowerCooldown = Powers.CooldownFrames;
    }

    /// <summary>A grab ends with its fighter free to act: a miss, the throw's last frame, a drop.</summary>
    private static void EndGrab(ref Fighter f)
    {
        GrabOver(ref f);
        f.Action = FighterAction.Idle;
        f.ActionFrame = 0;
    }

    /// <summary>
    /// A held fighter (special powers v1, 1.5): the grip counts down through the lift and the carry
    /// (not in hit-stop, and not once the throw has started), and in the carry only, a frame with a
    /// fresh press of Light, Heavy or Jump takes <see cref="Powers.MashFrames"/> more off it. The
    /// grab pass frees them at 0.
    /// </summary>
    private static void UpdateHeld(GameState state, ref Fighter f, Buttons pressed)
    {
        f.ActionFrame++;
        if (f.HeldBy == 0) return;
        ref readonly Fighter by = ref state.Fighters[f.HeldBy - 1];
        if (by.Action != FighterAction.Grab || (by.GrabPhase != GrabPhase.Lift && by.GrabPhase != GrabPhase.Carry)) return;
        f.GripFrames--;
        if (by.GrabPhase == GrabPhase.Carry && (pressed & (Buttons.Light | Buttons.Heavy | Buttons.Jump)) != 0)
            f.GripFrames -= Powers.MashFrames;
        if (f.GripFrames < 0) f.GripFrames = 0;
    }

    /// <summary>
    /// The grab pass, after <see cref="ResolveHits"/> (special powers v1, 1.4 to 1.7). First every
    /// pair, by the thrower's index: the held fighter is gone (knocked out of the hands by a hit with
    /// knockback, or out): the thrower is free and the cooldown starts; the thrower is no longer
    /// grabbing, or is off the ground: the held fighter is dropped; the grip has run out before the
    /// throw began: they break free; the throw's release frame: they are thrown; otherwise they are
    /// put where the hands are. Then anyone whose thrower was knocked out is let go. Last, each reach
    /// whose grab box is out (its frames GrabFrom to GrabUntil, not while frozen in hit-stop) catches
    /// the first fighter it can, lowest index first: so of two strongmen who catch each other on one
    /// frame the lower index wins, and a fighter caught this frame grabs nobody.
    /// </summary>
    private static void Grabs(GameState state, ReadOnlySpan<bool> frozen, MatchRules rules)
    {
        Fighter[] fighters = state.Fighters;
        int n = fighters.Length;
        FighterTuning t = rules.Tuning;
        for (int a = 0; a < n; a++)
        {
            ref Fighter f = ref fighters[a];
            if (f.GrabPhase == GrabPhase.None && f.Holding == 0) continue;
            bool grabbing = f.Action == FighterAction.Grab;
            if (f.Holding == 0)
            {
                if (!grabbing) GrabOver(ref f); // hit out of a reach or a follow-through
                continue;
            }
            int d = f.Holding - 1;
            ref Fighter v = ref fighters[d];
            if (v.HeldBy != a + 1 || v.Action != FighterAction.Held)
            {
                if (v.HeldBy == a + 1)
                {
                    v.HeldBy = 0;
                    v.GripFrames = 0;
                    v.GrabImmune = Powers.GrabImmuneFrames;
                }
                f.Holding = 0;
                if (grabbing) EndGrab(ref f);
                else GrabOver(ref f);
            }
            else if (!grabbing || !f.Grounded)
            {
                // A thrower who left the ground still grabbing (walked off, a launch pad) passes their
                // velocity on. One knocked out of the grab drops the held fighter in place: the hit's
                // knockback is the thrower's alone, so a teammate's rescue doesn't launch the rescued.
                if (grabbing) FreeHeld(ref v, f.Velocity.X, f.Velocity.Y, t);
                else FreeHeld(ref v, Fix.Zero, Fix.Zero, t);
                f.Holding = 0;
                if (grabbing) EndGrab(ref f);
                else GrabOver(ref f);
            }
            else if (v.GripFrames <= 0 && f.GrabPhase != GrabPhase.Throw)
            {
                // Broken free: a small hop, and the thrower is stunned (a plain stun, no weapon).
                FreeHeld(ref v, Fix.Zero, Powers.BreakHop, t);
                f.Holding = 0;
                GrabOver(ref f);
                Stun(ref f, Powers.BreakStunFrames, WeaponId.None, rules);
            }
            else if (f.GrabPhase == GrabPhase.Throw && f.ActionFrame == Powers.ReleaseFrame) Release(state, a, d, rules);
            else HoldAt(in f, ref v, a, rules);
        }
        for (int d = 0; d < n; d++)
        {
            ref Fighter v = ref fighters[d];
            if (v.HeldBy != 0 && fighters[v.HeldBy - 1].Holding != d + 1) FreeHeld(ref v, Fix.Zero, Fix.Zero, t); // their thrower was knocked out
        }
        for (int a = 0; a < n; a++)
        {
            ref Fighter f = ref fighters[a];
            if (f.Action != FighterAction.Grab || f.GrabPhase != GrabPhase.Reach || frozen[a]
                || f.ActionFrame < Powers.GrabFrom || f.ActionFrame >= Powers.GrabUntil) continue;
            var box = new FixRect(f.Position.X + Powers.BoxNear * f.Facing, f.Position.Y + Powers.BoxBottom,
                f.Position.X + Powers.BoxFar * f.Facing, f.Position.Y + Powers.BoxTop);
            for (int d = 0; d < n; d++)
            {
                if (!Grabbable(state, rules, a, d, box)) continue;
                Connect(state, a, d, rules);
                break;
            }
        }
    }

    /// <summary>
    /// Whether fighter <paramref name="d"/> can be caught by <paramref name="a"/>'s grab box (special
    /// powers v1, 1.4). Yes: any active opponent the box overlaps, whatever they are doing, a guard
    /// included. No: an ally; a fighter in a dodge's intangible frames (the grab just misses); one in
    /// Guts armor; one already held, carrying someone or riding a ball; one who left someone's hands
    /// less than GrabImmuneFrames ago; and, as for a swing, one behind a wall.
    /// </summary>
    private static bool Grabbable(GameState state, MatchRules rules, int a, int d, FixRect box)
    {
        ref readonly Fighter v = ref state.Fighters[d];
        if (Allies(rules, a, d) || !v.IsActive || !box.Overlaps(Hurtbox(in v, rules.Tuning))) return false;
        if (IsIntangible(in v, rules.Tuning) || v.ArmorFrames > 0 || v.GrabImmune > 0) return false;
        if (v.HeldBy != 0 || v.Holding != 0 || (v.StuckFrames > 0 && v.StuckTo < 0)) return false;
        return !WallBetween(state, state.Fighters[a].Position.X, v.Position.X, box);
    }

    /// <summary>
    /// The grab connects: no damage, both freeze ConnectHitStop frames, and the lift starts. Being
    /// grabbed ends the caught fighter's attack, dodge (which still costs its cooldown), root, stun,
    /// freeze and glue strand, and their own reach if they were grabbing; poison, slow, mark and a
    /// bucket stay on. The grip is GripFrames plus their Josh.
    /// </summary>
    private static void Connect(GameState state, int a, int d, MatchRules rules)
    {
        ref Fighter f = ref state.Fighters[a];
        ref Fighter v = ref state.Fighters[d];
        EndHold(ref v);
        if (v.StuckFrames > 0 && WeaponTable.Rows[v.StuckWeapon].Effect == WeaponEffect.Glue) Unstick(ref v);
        if (v.Action == FighterAction.Dodge) v.DodgeCooldown = rules.Tuning.DodgeCooldownFrames;
        if (v.Action == FighterAction.Grab) GrabOver(ref v);
        v.Action = FighterAction.Held;
        v.Move = MoveId.None;
        v.FlurryNext = MoveId.None;
        v.ActionFrame = 0;
        v.HitstunFrames = 0;
        v.AttackConnected = false;
        v.HeldBy = a + 1;
        v.GripFrames = Powers.GripFrames + v.Josh;
        v.ThrownBy = 0;
        v.HitStop = Math32.Max(v.HitStop, Powers.ConnectHitStop);
        f.GrabPhase = GrabPhase.Lift;
        f.ActionFrame = 0;
        f.AttackConnected = false;
        f.Holding = d + 1;
        f.Velocity.X = Fix.Zero;
        f.HitStop = Math32.Max(f.HitStop, Powers.ConnectHitStop);
        HoldAt(in f, ref v, a, rules);
    }

    /// <summary>
    /// A held fighter is where the hands are: in the lift, on a straight line from HoldAhead in front
    /// of the thrower's feet to HoldUp above them; from then on overhead. Never nearer than EdgeRoom
    /// to the blast zone's sides or top, so nobody is knocked out by being put there. Each frame held
    /// the thrower takes the KO credit (with fists), so whatever knocks the held fighter out there,
    /// or just after, is the thrower's KO.
    /// </summary>
    private static void HoldAt(in Fighter f, ref Fighter v, int a, MatchRules rules)
    {
        Fix ahead = Fix.Zero;
        Fix up = Powers.HoldUp;
        if (f.GrabPhase == GrabPhase.Lift)
        {
            ahead = Powers.HoldAhead * (Powers.LiftFrames - f.ActionFrame) / Powers.LiftFrames;
            up = Powers.HoldUp * f.ActionFrame / Powers.LiftFrames;
        }
        FixRect zone = rules.Stage.BlastZone;
        v.Position.X = Fix.Clamp(f.Position.X + ahead * f.Facing, zone.MinX + Powers.EdgeRoom, zone.MaxX - Powers.EdgeRoom);
        v.Position.Y = Fix.Min(f.Position.Y + up, zone.MaxY - Powers.EdgeRoom);
        v.Velocity = FixVec2.Zero;
        v.Grounded = false;
        v.LastHitBy = a + 1;
        v.LastHitTimer = rules.KoCreditFrames;
        v.LastHitWeapon = WeaponId.None;
        v.LastHitSweet = false;
    }

    /// <summary>
    /// A held fighter leaves the hands without a throw (dropped, or broken free): idle where they are
    /// at this velocity, their air jump, air dodge and recovery given back, and nobody can grab them
    /// for GrabImmuneFrames.
    /// </summary>
    private static void FreeHeld(ref Fighter v, Fix vx, Fix vy, FighterTuning t)
    {
        v.Action = FighterAction.Idle;
        v.ActionFrame = 0;
        v.Velocity = new FixVec2(vx, vy);
        v.Grounded = false;
        v.HeldBy = 0;
        v.GripFrames = 0;
        v.GrabImmune = Powers.GrabImmuneFrames;
        v.AirJumpsLeft = t.AirJumps;
        v.AirDodgeUsed = false;
        v.RecoveryUsed = false;
    }

    /// <summary>
    /// The throw's release (special powers v1, 1.6). The held fighter is put ahead of the thrower
    /// (straight above, if a wall stands in the way), never past the end of the platform the thrower
    /// stands on nor nearer than EdgeRoom to the blast zone's sides or top; takes the throw's damage
    /// as a soft hit with fists (so rage, a mark, the second wind, Guts, the KO credit and the record
    /// work as for any hit); and is then launched by the throw's own numbers, which rage does not
    /// scale: base + growth x Josh along the throw's angle, with hitstun of its stun + Josh / its
    /// divisor. The launch is a release, not a hit's knockback: Guts armor doesn't stop it, but an
    /// armored fighter flies with no hitstun (and so isn't drawn as thrown).
    /// </summary>
    private static void Release(GameState state, int a, int d, MatchRules rules)
    {
        ref Fighter f = ref state.Fighters[a];
        ref Fighter v = ref state.Fighters[d];
        FighterTuning t = rules.Tuning;
        int power = rules.PowerOf(a);
        Fix up = Powers.ReleaseUp[power];
        Fix x = f.Position.X + Powers.ReleaseAhead[power] * f.Facing;
        if (WallBetween(state, f.Position.X, x, new FixRect(f.Position.X, f.Position.Y, x, f.Position.Y + up + t.Height))) x = f.Position.X;
        var platforms = rules.Stage.Platforms;
        for (int i = 0; i < platforms.Count; i++)
        {
            FixRect plat = platforms[i];
            if (f.Position.Y == plat.MaxY && f.Position.X >= plat.MinX && f.Position.X <= plat.MaxX)
            {
                x = Fix.Clamp(x, plat.MinX, plat.MaxX);
                break;
            }
        }
        FixRect zone = rules.Stage.BlastZone;
        v.Position.X = Fix.Clamp(x, zone.MinX + Powers.EdgeRoom, zone.MaxX - Powers.EdgeRoom);
        v.Position.Y = Fix.Min(f.Position.Y + up, zone.MaxY - Powers.EdgeRoom);

        var hit = new Hit(Powers.ThrowHit[power]) { Soft = true };
        LandHit(state, a, d, in hit, f.Facing, freezeAttacker: false, rules);

        Fix kb = Powers.ThrowBase[power] + Powers.ThrowGrowth[power] * v.Josh;
        v.Velocity = new FixVec2(kb * Powers.ThrowX[power] * f.Facing, kb * Powers.ThrowY[power]);
        v.Grounded = false;
        v.Move = MoveId.None;
        v.ActionFrame = 0;
        if (v.ArmorFrames > 0)
        {
            v.Action = FighterAction.Idle; // armor keeps their footing: they can act at once in the air
            v.HitstunFrames = 0;
            v.ThrownBy = 0;
        }
        else
        {
            v.Action = FighterAction.Hitstun;
            v.HitstunFrames = Powers.ThrowStun[power] + v.Josh / Powers.ThrowStunDiv[power];
            v.ThrownBy = a + 1;
        }
        v.HeldBy = 0;
        v.GripFrames = 0;
        v.GrabImmune = Powers.GrabImmuneFrames;
        v.AirJumpsLeft = t.AirJumps;
        v.AirDodgeUsed = false;
        v.RecoveryUsed = false;
        f.Holding = 0;
    }
}
