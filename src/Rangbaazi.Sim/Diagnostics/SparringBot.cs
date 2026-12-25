using System;
using Rangbaazi.Sim.FixedMath;

namespace Rangbaazi.Sim.Diagnostics;

/// <summary>How quickly a <see cref="SparringBot"/> attacks, and how well it dodges.</summary>
public enum CpuLevel : byte
{
    /// <summary>
    /// Attacks on about 1 frame in 16 while in reach (~0.25 s on average, often less). Needs 10
    /// frames to react: enough for the neutral, side and down heavies and for a ground slam whose
    /// slammer starts at least ~0.8 m above its head, not for the up heavy or the jab. Dodges 1 in 4
    /// of those.
    /// </summary>
    Easy,

    /// <summary>
    /// Attacks on about 1 frame in 6 while in reach (~0.1 s on average). Reacts in 6 frames: every
    /// heavy and slam except the up heavy, not the jab. Dodges 1 in 3 of those.
    /// </summary>
    Normal,

    /// <summary>
    /// Attacks on about 1 frame in 2 while in reach: almost at once. Reacts in 3 frames, so it can
    /// parry anything, even the jab, and dodges 1 attack in 2. The smoke-test bot.
    /// </summary>
    Hard,
}

/// <summary>
/// A simple CPU opponent for smoke tests, soak tests, demos and the graybox's CPU players.
/// Not the real AI.
///
/// It is a pure function of (state, player, level): it reads <see cref="GameState"/> and returns
/// <see cref="Buttons"/>, and it never writes state or draws from the match RNG. Running it on
/// every peer therefore gives identical inputs, so it is safe to use inside rollback tests.
///
/// Behaviour: walk to the nearest opponent, turn to face them, attack when in reach, jump after
/// them if they are on a platform above, walk off a floating platform if they are below, and
/// recover when off the stage (air jump, then the up heavy, then an air dodge). Attacks are the
/// jab, a neutral heavy to punish an opponent it has parried, and a side heavy (or a neutral one
/// near the edge) to finish an opponent at high Josh, or at less Josh one near the stage's end: at
/// jab range, or with the side heavy's lunge from just outside it. It spot-dodges attacks that are
/// about to hit it, timed to parry.
///
/// It never walks past the edges of the main stage after an opponent who is off the side (it
/// waits at the edge instead), never jabs in the air when the drift would carry it off the stage,
/// and only uses heavies standing on the ground. Per-frame and per-attack hashes (not the match
/// RNG) decide when it attacks and which attacks it dodges, so mirrored bots don't trade forever;
/// <see cref="CpuLevel"/> sets those odds and its reaction time. Walking, chasing and recovery are
/// the same at every level.
/// </summary>
public static class SparringBot
{
    /// <summary>Stop walking at this distance; the jab hits out to ~1.5 m between centres.</summary>
    private static readonly Fix JabRange = Fix.FromRatio(6, 5);
    /// <summary>
    /// Jump after an opponent standing this much higher or more. It equals the height gap past which
    /// the bot no longer attacks (1 m), so there is no band in between where it would just stand
    /// under someone on a low step.
    /// </summary>
    private static readonly Fix ChaseHeight = Fix.One;
    private static readonly Fix ChaseDistance = Fix.FromInt(4);

    /// <summary>
    /// When chasing, aim no closer than this to either end of the main stage. Leaves room to stop
    /// (running stops in ~0.4 m, drifting in the air in ~0.6 m) and still reaches an opponent at
    /// the very edge with the jab, because EdgeMargin + StopDistance is less than JabRange: the
    /// bot can come to rest at most that far from the edge.
    /// </summary>
    private static readonly Fix EdgeMargin = Fix.One;

    /// <summary>Close enough to the chase point to stop pressing a direction.</summary>
    private static readonly Fix StopDistance = Fix.FromRatio(1, 8);

    /// <summary>An air jab must leave the bot at least this far inside the stage edge.</summary>
    private static readonly Fix LandingMargin = Fix.Half;

    /// <summary>
    /// The side heavy lunges about 0.7 m and friction then stops it. Only use it with at least this
    /// much stage ahead; nearer the edge, use the neutral heavy.
    /// </summary>
    private static readonly Fix LungeRoom = Fix.FromRatio(3, 2);

    /// <summary>The side heavy's lunge reaches a target this far ahead (its 0.7 m of travel and 1.5 m hitbox).</summary>
    private static readonly Fix LungeReach = Fix.FromRatio(11, 5);

    /// <summary>
    /// A heavy as a finisher (balance v1): jabs no longer launch far, so the ring-out is a heavy's
    /// job. Start throwing heavies as reads once the opponent's Josh is this high, anywhere on the stage.
    /// </summary>
    public const int FinisherJosh = 60;

    /// <summary>At <see cref="FinisherJosh"/> or more, 1 attack in this many is a heavy.</summary>
    public const int FinisherOdds = 3;

    /// <summary>
    /// The finisher comes from this much Josh on a target within <see cref="EdgeFinisherReach"/> of the
    /// main stage's end the hit would launch them towards, on 1 attack in <see cref="EdgeFinisherOdds"/>.
    /// </summary>
    public const int EdgeFinisherJosh = 40;
    public const int EdgeFinisherOdds = 2;
    public static readonly Fix EdgeFinisherReach = Fix.FromInt(8);

    /// <summary>
    /// How much bigger than an attack's hitbox to treat the danger zone, because both fighters move
    /// during the startup. Lunging moves get another metre.
    /// </summary>
    private static readonly Fix ThreatPadding = Fix.Half;

    /// <summary>How close to the ring's edge (battle royale) a bot will stand.</summary>
    private static readonly Fix RingMargin = Fix.FromInt(2);

    /// <summary>Press dodge this many frames before an attack's first active frame: inside the parry window.</summary>
    private const int ParryLead = 3;

    /// <summary>A weapon the bot throws (its row's cpuMax is -1) is thrown at an opponent lined up this close.</summary>
    private static readonly Fix ThrowRange = Fix.FromInt(5);

    /// <summary>The Crate Detonator is pressed again once an opponent is this close to one of the bot's crates.</summary>
    private static readonly Fix CrateNear = Fix.FromRatio(3, 2);

    /// <summary>
    /// The special power (special powers v1, 1.9). It grabs, instead of attacking, an opponent at
    /// <see cref="GrabJosh"/> or more, or anyone when it stands within <see cref="GrabEdgeReach"/> of
    /// the end of the floor it is on: 1 time in <see cref="GrabOdds"/> by level. Carrying, it walks
    /// to the nearer end and throws outward once within <see cref="CarryThrowWithin"/> of it (by
    /// power), or when the grip has <see cref="GripLow"/> frames or fewer left. Held, it presses
    /// Light afresh every <see cref="MashEvery"/> frames of the carry (by level).
    /// </summary>
    public const int GrabJosh = 30;
    public const int GripLow = 20;
    internal static readonly int[] GrabOdds = { 6, 3, 2 };
    internal static readonly int[] MashEvery = { 20, 12, 8 };
    public static readonly Fix GrabEdgeReach = Fix.FromInt(8);
    public static readonly Fix CarryStop = Fix.One;
    public static readonly Fix[] CarryThrowWithin = { Fix.Zero, Fix.FromInt(5), Fix.FromInt(4) };

    /// <summary>
    /// The bot's buttons for this frame. <paramref name="level"/> defaults to
    /// <see cref="CpuLevel.Hard"/>, which is what <see cref="SmokeScript"/> plays.
    /// </summary>
    public static Buttons Think(GameState state, MatchRules rules, int self, CpuLevel level = CpuLevel.Hard)
    {
        Skill skill = SkillFor(level); // validate first, so a bad level fails even when it can't act

        Fighter[] fighters = state.Fighters;
        ref readonly Fighter me = ref fighters[self];
        FixRect stage = rules.Stage.Platforms[0];
        FighterTuning t = rules.Tuning;

        if (me.HitStop > 0) return Buttons.None; // frozen: nothing it presses would do anything yet
        if (me.Action == FighterAction.Attack)
        {
            // A repeating weapon or a spray: keep the button held for the row's burst (shots or ticks).
            // Nothing else is held, so the Parat's guard never waits: its bash comes straight out.
            WeaponRow? firing = Weapons.RowOfMove(me.Move);
            // A blink below the stage top is a recovery: Up stays held, so it lands on a platform above.
            if (firing != null && firing.Use == WeaponUse.Blink) return me.Position.Y < stage.MaxY ? Buttons.Up : Buttons.None;
            return firing != null && (firing.Interval > 0 || firing.Use == WeaponUse.Spray) && me.BurstShots < firing.CpuBurst
                ? Buttons.Light : SteerDuringMove(in me, stage, t);
        }
        if (me.Action == FighterAction.Held) return Mash(state, in me, self, level);
        if (me.Action == FighterAction.Grab) return Carry(state, rules, in me, self, Simulation.RingHalf(rules, state.Frame));
        if (me.Action != FighterAction.Idle) return Buttons.None; // dodging, in hitstun, stunned or out

        Buttons last = me.PreviousButtons; // jump, attacks and dodge only fire on a fresh press
        bool canJump = (last & Buttons.Jump) == 0;
        bool canJab = (last & Buttons.Light) == 0;
        bool canHeavy = (last & Buttons.Heavy) == 0;
        bool canDodge = (last & Buttons.Dodge) == 0 && me.DodgeCooldown == 0 && (me.Grounded || !me.AirDodgeUsed);

        // Recovery: off the sides of the main stage, or below its top surface.
        bool offStage = me.Position.X < stage.MinX || me.Position.X > stage.MaxX
            || (!me.Grounded && me.Position.Y < stage.MaxY);
        if (offStage) return Recover(in me, rules.Stage, stage, canJump, canJab, canHeavy, canDodge);

        // The ring (battle royale): outside it, or within RingMargin of its edge, walk to the middle
        // before anything else.
        if (rules.RingCloseFrames > 0)
        {
            // A small ring keeps a smaller margin (half its half-width), so there is room left to fight in.
            Fix half = Simulation.RingHalf(rules, state.Frame);
            if (Fix.Abs(me.Position.X) > half - Fix.Min(RingMargin, half / 2))
            {
                return me.Position.X > Fix.Zero ? Buttons.Left : Buttons.Right;
            }
        }

        // A black hole near it (fun pass v1; owner pass v2: any hole, its own and its team's too, from
        // the moment it is thrown): run straight away, or, inside the distance a run can't get out
        // from at the hole's pull now, dodge away (its intangible frames ignore the pull). Not off the stage.
        int hole = PullingHole(state, rules, self);
        if (hole >= 0)
        {
            ref readonly Prop hp = ref state.Props[hole];
            int away = me.Position.X < hp.Position.X ? -1 : 1;
            if ((away < 0 && me.Position.X > stage.MinX + EdgeMargin) || (away > 0 && me.Position.X < stage.MaxX - EdgeMargin))
            {
                Buttons run = away < 0 ? Buttons.Left : Buttons.Right;
                WeaponRow holeRow = Weapons.ShotRow(in hp);
                Fix pull = Weapons.HolePull(in hp, holeRow);
                Fix escape = pull > t.RunSpeed ? holeRow.Reach - holeRow.Reach * t.RunSpeed / pull : Fix.Zero;
                if (me.Grounded && canDodge && Fix.Abs(hp.Position.X - me.Position.X) <= escape) return Buttons.Dodge | run;
                return run;
            }
        }

        int target = NearestOpponent(state, self, rules);
        if (target < 0) return Buttons.None;
        ref readonly Fighter op = ref fighters[target];

        // Defence first: a spot dodge doesn't move, so it can't take the bot off the stage.
        if (me.Grounded && canDodge && ShouldDodge(state, rules, self, skill)) return Buttons.Dodge;

        Fix dx = op.Position.X - me.Position.X;
        Fix dy = op.Position.Y - me.Position.Y;
        int dir = dx >= Fix.Zero ? 1 : -1;
        Buttons toward = dir > 0 ? Buttons.Right : Buttons.Left;

        Buttons b = Buttons.None;
        int floor = me.Grounded ? StandingOn(in me, rules.Stage) : -1;
        // Armed with a weapon it shouldn't press at fist range now, on the ground or in the air: a
        // Detonator whose crates are out (they would go off), or a row it only throws.
        WeaponRow armed = WeaponTable.Rows[(int)me.Weapon];
        bool holdFire = me.Weapon != WeaponId.None && ((armed.Use == WeaponUse.Detonate && OwnsDecoy(state, self)) || armed.CpuMax < Fix.Zero);

        // Weapons: empty-handed, fetch a box or loose weapon on the same platform; with a gun, the
        // bow, the bombs or the ball, fire from range once lined up. Melee weapons fight like fists.
        if (rules.Weapons && floor >= 0)
        {
            if (me.Weapon == WeaponId.None)
            {
                int item = NearestItem(state, rules, in me, self, rules.Stage.Platforms[floor]);
                if (item >= 0 && Fix.Abs(dx) > JabRange)
                {
                    Fix toItem = state.Props[item].Position.X - me.Position.X;
                    return toItem > Fix.Zero ? Buttons.Right : Buttons.Left;
                }
            }
            else
            {
                // The row's range: how far it is worth firing from (0: used like fists), and how
                // close is too close (a lobbed bomb would land behind them, or on the bot).
                WeaponRow held = WeaponTable.Rows[(int)me.Weapon];
                if (held.Use == WeaponUse.Detonate && holdFire)
                {
                    // Its crates are out: burst them once an opponent is beside one and the bot isn't.
                    if (canJab && CrateSprung(state, rules, self, held)) return Buttons.Light;
                }
                else if (held.CpuMax < Fix.Zero)
                {
                    // A row it throws (the Teleporter, kept for recovering when it is off the stage).
                    if (Fix.Abs(dy) < Fix.One && Fix.Abs(dx) <= ThrowRange)
                    {
                        if (me.Facing != dir) return toward;
                        return (last & Buttons.DropWeapon) == 0 && !Hesitates(state.Frame, self, skill.AttackOdds) ? Buttons.DropWeapon : Buttons.None;
                    }
                }
                else if (held.CpuMax > Fix.Zero && Fix.Abs(dy) < Fix.One && Fix.Abs(dx) <= held.CpuMax && Fix.Abs(dx) >= held.CpuMin)
                {
                    if (me.Facing != dir) return toward;
                    return canJab && !Hesitates(state.Frame, self, skill.AttackOdds) ? Buttons.Light : Buttons.None;
                }
            }
        }
        if (floor > 0 && dy < -Fix.One)
        {
            // On a floating platform with them below. There is no drop-through, so walk off the end
            // on their side. Waiting would freeze the bot (it can't jab that far down and only
            // chases upwards), giving a person a safe spot under the platform.
            FixRect p = rules.Stage.Platforms[floor];
            b |= op.Position.X * 2 < p.MinX + p.MaxX ? Buttons.Left : Buttons.Right;
        }
        else if (Fix.Abs(dx) <= JabRange && SafeToAttack(in me, stage, t))
        {
            if (holdFire) { } // nothing to press at fist range: it waits beside them
            else if (me.Facing != dir) b |= toward; // turn to face them
            else if (Fix.Abs(dy) < Fix.One && !Hesitates(state.Frame, self, skill.AttackOdds))
            {
                // Lunge room is measured on whatever it stands on: a floating platform's end is an edge too.
                FixRect ground = floor >= 0 ? rules.Stage.Platforms[floor] : stage;
                if (WantsGrab(state, rules, in me, in op, ground, self, level)) b |= Buttons.DropWeapon;
                else b |= Attack(in me, in op, ground, stage, t, state.Frame, self, toward, canJab, canHeavy);
            }
        }
        else if (floor >= 0 && canHeavy && me.Weapon == WeaponId.None && Fix.Abs(dx) <= LungeReach && Fix.Abs(dy) < Fix.One
            && LungeFinisher(in me, in op, dir, rules.Stage.Platforms[floor], stage, state.Frame, self, skill.AttackOdds))
        {
            b |= Buttons.Heavy | toward; // past jab range: the side heavy's lunge as a finisher
        }
        else
        {
            // Walk after them, but only as far as the edge margin: following an opponent who is
            // off the side is how the bot used to walk and drift off the stage itself.
            Fix goal = Fix.Clamp(op.Position.X, stage.MinX + EdgeMargin, stage.MaxX - EdgeMargin);
            Fix toGoal = goal - me.Position.X;
            if (toGoal > StopDistance) b |= Buttons.Right;
            else if (toGoal < -StopDistance) b |= Buttons.Left;
        }

        // Jump after them only when they stand on a platform above. Jumping at someone who is just
        // in the air above makes two bots take turns jumping at each other, with every jab whiffing
        // because the height gap changes faster than the jab comes out.
        if (me.Grounded && canJump && op.Grounded && dy >= ChaseHeight && Fix.Abs(dx) < ChaseDistance) b |= Buttons.Jump;
        return b;
    }

    /// <summary>
    /// Whether to grab the opponent in reach instead of attacking them (the caller has checked the
    /// reach, the height and the facing): it has a power, is on the ground with empty, free hands and
    /// the cooldown over, can press Throw afresh, the opponent can be grabbed (not dodging, armored,
    /// held, carrying, riding or just let go), and they have <see cref="GrabJosh"/> or more or the bot
    /// stands within <see cref="GrabEdgeReach"/> of an end of its floor; then 1 time in <see cref="GrabOdds"/>.
    /// </summary>
    private static bool WantsGrab(GameState state, MatchRules rules, in Fighter me, in Fighter op, FixRect ground, int self, CpuLevel level)
    {
        if (rules.PowerOf(self) == Power.None || !me.Grounded || me.Weapon != WeaponId.None || me.PowerCooldown > 0) return false;
        if ((me.PreviousButtons & Buttons.DropWeapon) != 0 || me.BucketFrames > 0 || Simulation.HandsTied(in me)) return false;
        if (Simulation.IsIntangible(in op, rules.Tuning) || op.ArmorFrames > 0 || op.GrabImmune > 0 || op.HeldBy != 0 || op.Holding != 0
            || (op.StuckFrames > 0 && op.StuckTo < 0)) return false;
        Fix toEnd = Fix.Min(me.Position.X - ground.MinX, ground.MaxX - me.Position.X);
        if (op.Josh < GrabJosh && toEnd > GrabEdgeReach) return false;
        var roll = new SimRandom(((ulong)(uint)state.Frame << 8) ^ (ulong)(uint)self ^ 0x6A09_E667_F3BC_C909UL);
        return roll.Chance(1, GrabOdds[(int)level]);
    }

    /// <summary>
    /// Mid-grab. Only the carry takes buttons: walk to the nearer end of the floor it stands on (in a
    /// battle royale, the nearer of that and the ring's edge), stopping <see cref="CarryStop"/> short
    /// of it, and throw outward (the direction is held on the press, which turns it first) once
    /// within <see cref="CarryThrowWithin"/> of the end, or when the grip is about to give.
    /// </summary>
    private static Buttons Carry(GameState state, MatchRules rules, in Fighter me, int self, Fix ring)
    {
        if (me.GrabPhase != GrabPhase.Carry || me.Holding == 0) return Buttons.None;
        int floor = StandingOn(in me, rules.Stage);
        FixRect ground = rules.Stage.Platforms[floor >= 0 ? floor : 0];
        Fix leftEnd = ground.MinX;
        Fix rightEnd = ground.MaxX;
        if (rules.RingCloseFrames > 0)
        {
            leftEnd = Fix.Max(leftEnd, -ring);
            rightEnd = Fix.Min(rightEnd, ring);
        }
        Fix toLeft = me.Position.X - leftEnd;
        Fix toRight = rightEnd - me.Position.X;
        Buttons outward = toLeft < toRight ? Buttons.Left : Buttons.Right;
        Fix toEnd = Fix.Min(toLeft, toRight);
        int power = rules.PowerOf(self);
        if (toEnd <= CarryThrowWithin[power] || state.Fighters[me.Holding - 1].GripFrames <= GripLow)
            return (me.PreviousButtons & Buttons.DropWeapon) == 0 ? outward | Buttons.DropWeapon : outward;
        return toEnd > CarryStop ? outward : Buttons.None;
    }

    /// <summary>Held: in the carry, a fresh Light press every <see cref="MashEvery"/> frames (the lift is closed to mashing).</summary>
    private static Buttons Mash(GameState state, in Fighter me, int self, CpuLevel level)
    {
        if (me.HeldBy == 0 || state.Fighters[me.HeldBy - 1].GrabPhase != GrabPhase.Carry) return Buttons.None;
        return (state.Frame + self) % MashEvery[(int)level] == 0 ? Buttons.Light : Buttons.None;
    }

    /// <summary>
    /// Jab by default. Heavies only standing on the ground, when they can't be interrupted, or as a
    /// read once the opponent is at <see cref="FinisherJosh"/>:
    /// <list type="bullet">
    /// <item>a neutral heavy into an opponent the bot has parried, while enough stun is left for it
    /// to land (otherwise a jab);</item>
    /// <item>a heavy into the recovery of an opponent's move that has more frames left than the
    /// heavy's startup (a whiffed heavy, for example);</item>
    /// <item>as a finisher (<see cref="FinisherOddsOn"/>), a heavy on 1 attack in its odds. Against an
    /// opponent who is free to act, the heavy's slow startup can be jabbed or dodged.</item>
    /// </list>
    /// The side heavy when there is room to lunge on <paramref name="ground"/> (the platform the bot
    /// stands on), the neutral heavy otherwise.
    /// </summary>
    private static Buttons Attack(in Fighter me, in Fighter op, FixRect ground, FixRect stage, FighterTuning t, int frame, int self,
        Buttons toward, bool canJab, bool canHeavy)
    {
        if (me.Grounded && canHeavy)
        {
            if (op.Action == FighterAction.Stunned)
            {
                if (op.HitStop + op.HitstunFrames > t.Moves.NeutralHeavy.Startup) return Buttons.Heavy;
                return canJab ? Buttons.Light : Buttons.None; // too little stun left for the heavy to land
            }

            Fix lungeEnd = me.Position.X + LungeRoom * me.Facing;
            bool room = lungeEnd > ground.MinX && lungeEnd < ground.MaxX;

            // Punish a move with no active frame left (the state shows the frame just played, so
            // its last active frame counts as spent), with whichever heavy lands before the
            // opponent can act again: the side heavy if it fits and there's room, else the neutral one.
            MoveData? theirs = Simulation.CurrentMove(in op, t);
            if (theirs != null && op.ActionFrame + 1 >= theirs.Startup + theirs.Active)
            {
                int left = op.HitStop + theirs.TotalFrames - op.ActionFrame;
                if (room && left > t.Moves.SideHeavy.Startup) return Buttons.Heavy | toward;
                if (left > t.Moves.NeutralHeavy.Startup) return Buttons.Heavy;
            }
            int odds = FinisherOddsOn(in op, me.Facing, stage);
            if (odds > 0 && PicksHeavy(frame, self, odds)) return room ? Buttons.Heavy | toward : Buttons.Heavy;
        }
        return canJab ? Buttons.Light : Buttons.None;
    }

    /// <summary>
    /// The finisher's odds on this target, launched in direction <paramref name="dir"/>:
    /// <see cref="EdgeFinisherOdds"/>, <see cref="FinisherOdds"/>, or 0 when a heavy wouldn't ring
    /// them out yet.
    /// </summary>
    private static int FinisherOddsOn(in Fighter op, int dir, FixRect stage)
    {
        Fix toEdge = dir > 0 ? stage.MaxX - op.Position.X : op.Position.X - stage.MinX;
        if (op.Josh >= EdgeFinisherJosh && toEdge <= EdgeFinisherReach) return EdgeFinisherOdds;
        return op.Josh >= FinisherJosh ? FinisherOdds : 0;
    }

    /// <summary>
    /// Whether to lunge with the side heavy at a target past jab range (the caller has checked the
    /// reach, the height and the bot's hands): only as a finisher, with room for the lunge on the
    /// platform it stands on, and only at a target who can't get a jab in first: one in the air, in
    /// hitstun or in a dodge.
    /// </summary>
    private static bool LungeFinisher(in Fighter me, in Fighter op, int dir, FixRect ground, FixRect stage, int frame, int self, int attackOdds)
    {
        if (op.Grounded && op.Action != FighterAction.Hitstun && op.Action != FighterAction.Dodge) return false;
        Fix lungeEnd = me.Position.X + LungeRoom * dir;
        if (lungeEnd <= ground.MinX || lungeEnd >= ground.MaxX) return false;
        int odds = FinisherOddsOn(in op, dir, stage);
        return odds > 0 && !Hesitates(frame, self, attackOdds) && PicksHeavy(frame, self, odds);
    }

    /// <summary>
    /// The nearest box or loose weapon resting on this platform within 5 m, or -1. A decoy looks
    /// like a box to everyone but its owner's side, so the bot walks to those too.
    /// </summary>
    private static int NearestItem(GameState state, MatchRules rules, in Fighter me, int self, FixRect floor)
    {
        Prop[] props = state.Props;
        int best = -1;
        Fix bestDist = Fix.Zero;
        for (int i = 0; i < props.Length; i++)
        {
            ref readonly Prop p = ref props[i];
            bool decoy = p.Kind == PropKind.Shot && p.Shot == ShotKind.Decoy && (p.Owner < 0 || !Simulation.Allies(rules, self, p.Owner));
            if ((p.Kind != PropKind.Box && p.Kind != PropKind.Item && !decoy) || !p.Grounded || p.IgnoreFighter == self + 1) continue;
            if (p.Position.Y != floor.MaxY || p.Position.X < floor.MinX || p.Position.X > floor.MaxX) continue;
            Fix d = Fix.Abs(p.Position.X - me.Position.X);
            if (d > Fix.FromInt(5)) continue;
            if (best < 0 || d < bestDist)
            {
                best = i;
                bestDist = d;
            }
        }
        return best;
    }

    /// <summary>
    /// Off the stage: steer home, air-jump, then up heavy, then air-dodge up and home. Each is saved
    /// until falling below the stage top: using one while still above it wastes it (a falling
    /// fighter gains the most), and a bot that drifted out above the stage would have nothing left
    /// by the time it needs it.
    /// </summary>
    private static Buttons Recover(in Fighter me, StageDefinition arena, FixRect stage, bool canJump, bool canJab, bool canHeavy, bool canDodge)
    {
        Buttons home = me.Position.X < Fix.Zero ? Buttons.Right : Buttons.Left;
        bool falling = me.Velocity.Y < Fix.Zero && me.Position.Y < stage.MaxY;
        if (!falling) return home;
        // A Teleporter with a blink left goes first, when there is a platform to blink onto (facing home).
        WeaponRow held = WeaponTable.Rows[(int)me.Weapon];
        if (held.Use == WeaponUse.Blink && me.WeaponSupply > 0)
        {
            Fighter facingHome = me;
            facingHome.Facing = me.Position.X < Fix.Zero ? 1 : -1;
            if (Simulation.BlinkSpot(arena, in facingHome, held.Reach, true, out _)) return canJab ? home | Buttons.Up | Buttons.Light : home;
        }
        if (me.AirJumpsLeft > 0) return canJump ? home | Buttons.Jump : home;
        if (!me.RecoveryUsed) return canHeavy ? home | Buttons.Up | Buttons.Heavy : home;
        return canDodge ? home | Buttons.Up | Buttons.Dodge : home;
    }

    /// <summary>Whether the bot owns a decoy on the stage (a Crate Detonator's rigged crate, or a Decoy Crate).</summary>
    private static bool OwnsDecoy(GameState state, int self)
    {
        Prop[] props = state.Props;
        for (int i = 0; i < props.Length; i++)
            if (props[i].Kind == PropKind.Shot && props[i].Shot == ShotKind.Decoy && props[i].Owner == self) return true;
        return false;
    }

    /// <summary>
    /// Time to burst its crates: an opponent stands within 1.5 m of one of the bot's decoys, and the
    /// bot itself is clear (by a metre) of every one's blast, since they all go off together.
    /// </summary>
    private static bool CrateSprung(GameState state, MatchRules rules, int self, WeaponRow detonator)
    {
        Fighter[] fighters = state.Fighters;
        Prop[] props = state.Props;
        Fix clear = detonator.BlastHalf + Fix.One;
        for (int i = 0; i < props.Length; i++)
        {
            ref readonly Prop p = ref props[i];
            if (p.Kind != PropKind.Shot || p.Shot != ShotKind.Decoy || p.Owner != self) continue;
            if (Fix.Abs(fighters[self].Position.X - p.Position.X) <= clear && Fix.Abs(fighters[self].Position.Y - p.Position.Y) <= clear) return false;
        }
        for (int i = 0; i < props.Length; i++)
        {
            ref readonly Prop p = ref props[i];
            if (p.Kind != PropKind.Shot || p.Shot != ShotKind.Decoy || p.Owner != self) continue;
            for (int d = 0; d < fighters.Length; d++)
            {
                if (Simulation.Allies(rules, self, d) || !fighters[d].IsActive) continue;
                if (Fix.Abs(fighters[d].Position.X - p.Position.X) <= CrateNear && Fix.Abs(fighters[d].Position.Y - p.Position.Y) < Fix.One) return true;
            }
        }
        return false;
    }

    /// <summary>During a move the bot can steer (the up heavy), steer home if it is off the side.</summary>
    private static Buttons SteerDuringMove(in Fighter me, FixRect stage, FighterTuning t)
    {
        MoveData? m = Simulation.CurrentMove(in me, t);
        if (m == null || !m.AirControl || me.Grounded) return Buttons.None;
        if (me.Position.X > stage.MaxX - EdgeMargin) return Buttons.Left;
        if (me.Position.X < stage.MinX + EdgeMargin) return Buttons.Right;
        return Buttons.None;
    }

    /// <summary>
    /// True when an opponent's attack is about to hit the bot, the bot can react to it in time to
    /// parry, and the per-attack roll says this is one it dodges. A dodge pressed while the attacker
    /// is on frame <c>a</c> starts this frame, as the attacker reaches frame <c>a + 1</c>; it is
    /// useful only if <c>a + 1</c> is at most the frame the hitbox first reaches the bot, and parries
    /// if that frame falls in its parry window. For most moves that is the first active frame; a
    /// ground slam reaches the bot only after plunging down to it. An attacker frozen in hit-stop
    /// is skipped until it moves again, since its timing is on hold.
    /// </summary>
    private static bool ShouldDodge(GameState state, MatchRules rules, int self, Skill skill)
    {
        Fighter[] fighters = state.Fighters;
        ref readonly Fighter me = ref fighters[self];
        FixRect hurtbox = Simulation.Hurtbox(in me, rules.Tuning);

        for (int i = 0; i < fighters.Length; i++)
        {
            ref readonly Fighter op = ref fighters[i];
            // Only an attack in progress can be a threat (CurrentMove is null otherwise): asked first.
            if (op.Action != FighterAction.Attack || op.AttackConnected || op.HitStop > 0) continue;
            if (Simulation.Allies(rules, self, i)) continue; // itself, or a teammate's swing
            MoveData? m = Simulation.CurrentMove(in op, rules.Tuning);
            if (m == null) continue;

            int a = op.ActionFrame;
            int arrives = m.Startup;
            if (m.PlungeSpeed != Fix.Zero && !SlamArrival(in op, m, a, hurtbox, rules.Stage, out arrives)) continue;

            // One chance per attack, on the frame it would press to parry. If it can't act then
            // (or the roll says no), it doesn't get another try later in the same attack. Asked
            // before the boxes below (both must pass, and neither has a side effect), so every
            // other frame skips them.
            int pressAt = Math32.Max(skill.Reaction, arrives - ParryLead);
            if (a != pressAt || pressAt >= arrives) continue;

            // Is the bot in the way? It decides once, so judge where it could be by the time the
            // attack arrives (moving on as it is, then braking), not only where it stands now:
            // a bot walking in would otherwise step into an attack it had judged out of reach.
            FixRect box = Simulation.MoveHitbox(in op, m);
            Fix pad = m.LungeSpeed != Fix.Zero ? ThreatPadding + Fix.One : ThreatPadding;
            Fix bottom = m.PlungeSpeed != Fix.Zero ? hurtbox.MinY : box.MinY - pad; // a slam's height is SlamArrival's job
            var danger = new FixRect(box.MinX - pad, bottom, box.MaxX + pad, Fix.Max(box.MaxY + pad, hurtbox.MaxY));
            if (!danger.Overlaps(Reach(in me, hurtbox, arrives - a, rules.Tuning))) continue;

            if (DodgesAttack(state.Frame - a, i, self, skill.DodgeOdds)) return true;
        }
        return false;
    }

    /// <summary>
    /// The hurtbox stretched sideways over where the fighter could be in <paramref name="frames"/>
    /// frames: carrying on at its current speed, then braking to a stop.
    /// </summary>
    private static FixRect Reach(in Fighter me, FixRect hurtbox, int frames, FighterTuning t)
    {
        Fix vx = me.Velocity.X;
        if (vx == Fix.Zero || frames <= 0) return hurtbox;
        Fix brake = me.Grounded ? t.GroundAccel : t.AirAccel;
        Fix travel = Fix.Abs(vx) * frames + vx * vx / (brake * 2);
        return vx > Fix.Zero
            ? new FixRect(hurtbox.MinX, hurtbox.MinY, hurtbox.MaxX + travel, hurtbox.MaxY)
            : new FixRect(hurtbox.MinX - travel, hurtbox.MinY, hurtbox.MaxX, hurtbox.MaxY);
    }

    /// <summary>
    /// When a ground slam on attack frame <paramref name="a"/> will first come down to the height of
    /// <paramref name="hurtbox"/>, as an attack frame. False if it never will: it is already below
    /// the bot, it lands on a platform above the bot first, or its active frames run out before it
    /// gets there. It hangs at its height until its startup ends, then drops PlungeSpeed every
    /// frame. Whether it lines up with the bot sideways is checked by the caller.
    /// </summary>
    private static bool SlamArrival(in Fighter op, MoveData m, int a, FixRect hurtbox, StageDefinition stage, out int arrives)
    {
        arrives = 0;

        // It lands on the highest platform top under it, as Simulation's one-way platforms do.
        Fix land = stage.BlastZone.MinY;
        for (int p = 0; p < stage.Platforms.Count; p++)
        {
            FixRect plat = stage.Platforms[p];
            if (op.Position.X >= plat.MinX && op.Position.X <= plat.MaxX && plat.MaxY <= op.Position.Y && plat.MaxY > land)
                land = plat.MaxY;
        }
        if (land + m.HitboxBottom >= hurtbox.MaxY) return false; // stops above the bot's head

        // It only moves down, and its hitbox is out from its next plunge frame (or its landing
        // frame) on: if the hitbox's top is already no higher than the bot's feet by then, it can't touch.
        if (Fix.Max(op.Position.Y - m.PlungeSpeed, land) + m.HitboxTop <= hurtbox.MinY) return false;

        // Frame `start` is the next one on which it drops; after j more frames it overlaps once
        // (y - PlungeSpeed * (j + 1)) + HitboxBottom is below the hurtbox top.
        int start = Math32.Max(a + 1, m.Startup);
        Fix gap = op.Position.Y + m.HitboxBottom - hurtbox.MaxY;
        arrives = gap < Fix.Zero ? start : start + (gap / m.PlungeSpeed).FloorToInt();
        return arrives < m.Startup + m.Active;
    }

    /// <summary>
    /// A jab locks out steering until it ends, and in the air the fighter keeps drifting. On the
    /// ground friction stops it; in the air, only attack if the drift (through the whole attack,
    /// then braking by steering) still ends over the main stage, or the bot can jab itself off the
    /// side and below the reach of its air jump. Above the stage top with x over the stage at both
    /// ends of the drift, it lands on the stage whenever it comes down.
    /// </summary>
    private static bool SafeToAttack(in Fighter me, FixRect stage, FighterTuning t)
    {
        if (me.Grounded) return true;
        Fix vx = me.Velocity.X;
        Fix brake = vx * Fix.Abs(vx) / (t.AirAccel * 2);
        Fix endX = me.Position.X + vx * t.Moves.Jab.TotalFrames + brake;
        return endX >= stage.MinX + LandingMargin && endX <= stage.MaxX - LandingMargin;
    }

    /// <summary>Index of the platform the fighter is standing on, or -1. Platform 0 is the main stage.</summary>
    private static int StandingOn(in Fighter me, StageDefinition stage)
    {
        var platforms = stage.Platforms;
        for (int i = 0; i < platforms.Count; i++)
        {
            FixRect p = platforms[i];
            if (me.Position.Y == p.MaxY && me.Position.X >= p.MinX && me.Position.X <= p.MaxX) return i;
        }
        return -1;
    }

    /// <summary>
    /// What a level changes. The bot attacks on about 1 eligible frame in AttackOdds, needs
    /// Reaction frames to see an attack coming, and dodges 1 attack in DodgeOdds.
    /// </summary>
    internal readonly struct Skill
    {
        public readonly int AttackOdds;
        public readonly int Reaction;
        public readonly int DodgeOdds;

        public Skill(int attackOdds, int reaction, int dodgeOdds)
        {
            AttackOdds = attackOdds;
            Reaction = reaction;
            DodgeOdds = dodgeOdds;
        }
    }

    internal static Skill SkillFor(CpuLevel level) => level switch
    {
        CpuLevel.Easy => new Skill(attackOdds: 16, reaction: 10, dodgeOdds: 4),
        CpuLevel.Normal => new Skill(attackOdds: 6, reaction: 6, dodgeOdds: 3),
        CpuLevel.Hard => new Skill(attackOdds: 2, reaction: 3, dodgeOdds: 2),
        _ => throw new ArgumentOutOfRangeException(nameof(level), level, "Unknown CPU level."),
    };

    /// <summary>The bot attacks on about 1 eligible frame in this many.</summary>
    internal static int JabOdds(CpuLevel level) => SkillFor(level).AttackOdds;

    /// <summary>
    /// The nearest black hole within its reach of the bot, whoever threw it and whether it is open
    /// yet or still flying (owner pass v2: a hole pulls everyone), or -1.
    /// </summary>
    private static int PullingHole(GameState state, MatchRules rules, int self)
    {
        ref readonly Fighter me = ref state.Fighters[self];
        int best = -1;
        Fix bestDist = Fix.Zero;
        for (int i = 0; i < state.Props.Length; i++)
        {
            ref readonly Prop p = ref state.Props[i];
            if (p.Kind != PropKind.Shot || p.Shot != ShotKind.Hole) continue;
            WeaponRow row = Weapons.ShotRow(in p);
            Fix d = Fix.Abs(p.Position.X - me.Position.X);
            if (d >= row.Reach) continue;
            if (best < 0 || d < bestDist)
            {
                best = i;
                bestDist = d;
            }
        }
        return best;
    }

    /// <summary>
    /// The nearest fighter who is still in and isn't on the bot's team, or -1. A fighter hidden in a
    /// cloud is only seen from 2 m or nearer.
    /// </summary>
    private static int NearestOpponent(GameState state, int self, MatchRules rules)
    {
        Fighter[] fighters = state.Fighters;
        FixVec2 at = fighters[self].Position;
        int best = -1;
        Fix bestDist = Fix.Zero;
        for (int i = 0; i < fighters.Length; i++)
        {
            if (Simulation.Allies(rules, self, i) || !fighters[i].IsActive) continue;
            Fix d = (fighters[i].Position - at).LengthSquared;
            if (best >= 0 && d >= bestDist) continue; // no nearer than the best so far: hidden or not doesn't matter
            if (d > Weapons.HiddenSeen * Weapons.HiddenSeen && Simulation.IsHidden(state, rules, i)) continue;
            best = i;
            bestDist = d;
        }
        return best;
    }

    /// <summary>Holds back from attacking on (odds - 1) frames in odds, differently per player.</summary>
    private static bool Hesitates(int frame, int self, int odds)
    {
        var hash = new SimRandom(((ulong)(uint)frame << 8) ^ (ulong)(uint)self ^ 0xA5A5_5A5A_C3C3_3C3CUL);
        return hash.Chance(odds - 1, odds);
    }

    /// <summary>Whether this frame's attack is a heavy read: 1 in <paramref name="odds"/>, differently per player.</summary>
    private static bool PicksHeavy(int frame, int self, int odds)
    {
        var hash = new SimRandom(((ulong)(uint)frame << 8) ^ (ulong)(uint)self ^ 0x9E37_79B9_7F4A_7C15UL);
        return hash.Chance(1, odds);
    }

    /// <summary>
    /// Dodges 1 attack in <paramref name="odds"/>. Rolled once per attack (keyed by the frame it
    /// started and who threw it), so waiting a frame doesn't give the bot another try.
    /// </summary>
    internal static bool DodgesAttack(int attackStart, int attacker, int self, int odds)
    {
        var hash = new SimRandom(((ulong)(uint)attackStart << 16) ^ ((ulong)(uint)attacker << 8) ^ (ulong)(uint)self
            ^ 0x3C6E_F372_FE94_F82BUL);
        return hash.Chance(1, odds);
    }
}
