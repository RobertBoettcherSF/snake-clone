with Interfaces;

package body Snake
  with SPARK_Mode
is
   use Interfaces;

   procedure Seed_Rng (R : out Rng_State; Seed : Seed_Value) is
   begin
      R.State := Seed;
   end Seed_Rng;

   procedure Next_Random
     (R : in out Rng_State; Limit : Integer; Result : out Integer)
   is
      S : Unsigned_32 := Unsigned_32 (R.State);
   begin
      S := S * 1_103_515_245 + 12_345;
      S := S and 16#7FFF_FFFF#;
      R.State := Integer (S);
      Result := Integer (S rem Unsigned_32 (Limit));
   end Next_Random;

   function Opposite (D : Direction) return Direction is
     (case D is
         when Up    => Down,
         when Down  => Up,
         when Left  => Right,
         when Right => Left);

   function Code_Of (D : Direction) return Dir_Code is
     (case D is
         when Up    => 1,
         when Right => 2,
         when Down  => 3,
         when Left  => 4);

   function Dir_Of (Code : Dir_Code) return Direction is
     (case Code is
         when 1 => Up,
         when 2 => Right,
         when 3 => Down,
         when 4 => Left);

   function Step_To (P : Position; D : Direction) return Position is
      X : Integer := P.X;
      Y : Integer := P.Y;
   begin
      case D is
         when Up    => Y := Y - 1;
         when Down  => Y := Y + 1;
         when Left  => X := X - 1;
         when Right => X := X + 1;
      end case;
      return (if X in Cell_X and then Y in Cell_Y then (X => X, Y => Y) else P);
   end Step_To;

   procedure Ahead
     (P : Position; D : Direction; Next : out Position; Valid : out Boolean)
   is
   begin
      Next := Step_To (P, D);
      Valid := Next /= P;
   end Ahead;

   function Head (W : World) return Position is (W.Segments (1));

   function Occupies
     (W : World; P : Position; Ignore_Tail : Boolean) return Boolean
   is
      Last : constant Length_Count :=
        (if Ignore_Tail then W.Length - 1 else W.Length);
   begin
      for I in 1 .. Last loop
         if W.Segments (I).X = P.X and then W.Segments (I).Y = P.Y then
            return True;
         end if;
      end loop;
      return False;
   end Occupies;

   function Cell (W : World; X : Cell_X; Y : Cell_Y) return Cell_Kind is
   begin
      if W.Food.X = X and then W.Food.Y = Y then
         return Pellet;
      end if;
      if W.Segments (1).X = X and then W.Segments (1).Y = Y then
         return Head_Cell;
      end if;
      for I in 2 .. W.Length loop
         if W.Segments (I).X = X and then W.Segments (I).Y = Y then
            return Body_Cell;
         end if;
      end loop;
      return Empty;
   end Cell;

   function Immediate_Fatal (W : World; D : Direction) return Boolean is
      Ok     : Boolean;
      Next_P : Position;
   begin
      if D = Opposite (W.Dir) then
         return True;
      end if;
      Ahead (W.Segments (1), D, Next_P, Ok);
      return not Ok
        or else Occupies (W, Next_P, Ignore_Tail => Next_P /= W.Food);
   end Immediate_Fatal;

   function Has_Escape (W : World) return Boolean is
   begin
      for D in Direction loop
         if not Immediate_Fatal (W, D) then
            return True;
         end if;
      end loop;
      return False;
   end Has_Escape;

   function Reachable_Free (W : World) return Natural is
      Visited : array (Cell_X, Cell_Y) of Boolean :=
        [others => [others => False]];
      Queue   : Cell_Queue with Relaxed_Initialization;
      Head_Q  : Integer := 1;
      Tail_Q  : Integer := 2;    --  Tail_Q - 2 cells found so far
      Cur, Nxt : Position;
      Ok      : Boolean;
   begin
      Queue (1) := W.Segments (1);
      Visited (Queue (1).X, Queue (1).Y) := True;
      for Iter in 1 .. Grid_Cells loop
         pragma Loop_Invariant
           (Head_Q = Iter and then Tail_Q in 2 .. 4 * Iter - 2
            and then (for all I in 1 .. Tail_Q - 1 => Queue (I)'Initialized));
         exit when Head_Q >= Tail_Q;
         Cur := Queue (Head_Q);
         Head_Q := Head_Q + 1;
         for D in Direction loop
            pragma Loop_Invariant
              (Tail_Q in 2 .. 4 * Iter - 2 + Direction'Pos (D)
               and then (for all I in 1 .. Tail_Q - 1 => Queue (I)'Initialized));
            Ahead (Cur, D, Nxt, Ok);
            if Ok
              and then not Visited (Nxt.X, Nxt.Y)
              and then not Occupies (W, Nxt, Ignore_Tail => False)
            then
               Visited (Nxt.X, Nxt.Y) := True;
               Queue (Tail_Q) := Nxt;
               Tail_Q := Tail_Q + 1;
            end if;
         end loop;
      end loop;
      return Tail_Q - 2;
   end Reachable_Free;

   function Interval_Ms (W : World) return Integer is
     (Integer'Max (Min_Interval, Base_Interval - Interval_Step * Pellets (W)));

   function Fitness_Of (Score : Score_Value; Turns : Turn_Count) return Integer
   is (Score * Fitness_Scale - Turns);

   procedure Place_Food (W : in out World) is
      Empty_Count : Natural := 0;
      Pick        : Integer;
      Seen        : Natural := 0;
   begin
      for Y in Cell_Y loop
         pragma Loop_Invariant (Empty_Count <= (Y - 1) * Grid_Width);
         for X in Cell_X loop
            pragma Loop_Invariant (Empty_Count <= (Y - 1) * Grid_Width + (X - 1));
            if not Occupies (W, (X, Y), False) then
               Empty_Count := Empty_Count + 1;
            end if;
         end loop;
      end loop;
      if Empty_Count = 0 then
         W.Alive := False;
         return;
      end if;
      Next_Random (W.Pellet_Rng, Empty_Count, Pick);
      --  Pick < Empty_Count, so the scan always finds the Pick-th empty cell.
      for Y in Cell_Y loop
         pragma Loop_Invariant (Seen <= (Y - 1) * Grid_Width);
         for X in Cell_X loop
            pragma Loop_Invariant (Seen <= (Y - 1) * Grid_Width + (X - 1));
            if not Occupies (W, (X, Y), False) then
               if Seen = Pick then
                  W.Food := (X, Y);
                  return;
               end if;
               Seen := Seen + 1;
            end if;
         end loop;
      end loop;
   end Place_Food;

   procedure Slide
     (Segs : in out Body_Array;
      Len  : in out Body_Length;
      Next : Position;
      Grow : Boolean)
   is
   begin
      if Grow then
         for I in reverse 1 .. Len loop
            Segs (I + 1) := Segs (I);
         end loop;
         Len := Len + 1;
      else
         for I in reverse 2 .. Len loop
            Segs (I) := Segs (I - 1);
         end loop;
      end if;
      Segs (1) := Next;
   end Slide;

   procedure Note_Action
     (W : in out World; D : Direction; From_Auto : Boolean)
   is
   begin
      if W.Log_Count < Max_Log then
         W.Log_Count := W.Log_Count + 1;
         W.Log (W.Log_Count) := Code_Of (D) + (if From_Auto then 10 else 0);
      else
         --  Cap is fixed (no heap). Drop later moves and say so.
         W.Log_Truncated := True;
      end if;
   end Note_Action;

   procedure Mix (H : in out Unsigned_32; V : Natural) is
   begin
      H := (H xor Unsigned_32 (V)) * 16_777_619;
   end Mix;

   procedure Refresh_Hash (W : in out World) is
      H : Unsigned_32 := 16#811C_9DC5#;
   begin
      Mix (H, W.Length);
      Mix (H, W.Score);
      Mix (H, W.Turns);
      Mix (H, Pellets (W));
      Mix (H, W.Food.X);
      Mix (H, W.Food.Y);
      Mix (H, Code_Of (W.Dir));
      Mix (H, W.Pellet_Seed);
      Mix (H, W.Behaviour_Seed);
      Mix (H, W.Pellet_Rng.State);
      Mix (H, W.Behaviour_Rng.State);
      Mix (H, (if W.Alive then 1 else 0));
      if Has_Won (W) then
         Mix (H, 3);
      end if;
      Mix (H, Death_Cause'Pos (W.Death_Reason));
      Mix (H, W.Enclosed_Area);
      Mix (H, W.Log_Count);
      Mix (H, (if W.Log_Truncated then 1 else 0));
      for I in 1 .. W.Length loop
         Mix (H, W.Segments (I).X);
         Mix (H, W.Segments (I).Y);
      end loop;
      W.Hash := Integer (H and 16#7FFF_FFFF#);
   end Refresh_Hash;

   procedure Refresh_Bests (W : in out World) is
   begin
      if W.Score > W.Best_Score then
         W.Best_Score := W.Score;
         W.Best_Turns := W.Turns;
      elsif W.Score = W.Best_Score
        and then W.Score > 0
        and then (W.Best_Turns = 0 or else W.Turns < W.Best_Turns)
      then
         W.Best_Turns := W.Turns;
      end if;
      if W.Length > W.Best_Length then
         W.Best_Length := W.Length;
      end if;
   end Refresh_Bests;

   procedure Init
     (W               : out World;
      Pellet_Seed     : Seed_Value;
      Behaviour_Seed  : Seed_Value;
      Best_Score      : Score_Value;
      Best_Turns      : Turn_Count;
      Best_Length     : Length_Count)
   is
   begin
      W := (Best_Score     => Best_Score,
            Best_Turns     => Best_Turns,
            Best_Length    => Length_Count'Max (Best_Length, Start_Length),
            Pellet_Seed    => Pellet_Seed,
            Behaviour_Seed => Behaviour_Seed,
            others         => <>);
      W.Segments (1) := Start_Head;
      W.Segments (2) := Start_Neck;
      W.Segments (3) := Start_Tail;
      Seed_Rng (W.Pellet_Rng, Pellet_Seed);
      Seed_Rng (W.Behaviour_Rng, Behaviour_Seed);
      Place_Food (W);
      W.Enclosed_Area := Reachable_Free (W);
      Refresh_Hash (W);
   end Init;

   procedure Set_Pending (W : in out World; D : Direction) is
   begin
      if D /= Opposite (W.Dir) then
         W.Pending := D;
      end if;
   end Set_Pending;

   procedure Set_Paused (W : in out World; Paused : Boolean) is
   begin
      W.Paused := Paused;
   end Set_Paused;

   procedure Set_Auto (W : in out World; On : Boolean) is
   begin
      W.Auto_On := On;
   end Set_Auto;

   procedure Step (W : in out World) is
      Valid  : Boolean;
      Next_P : Position;
      Eating : Boolean;
   begin
      W.Last_Event := None;
      if not W.Alive or else W.Paused or else Has_Won (W) then
         return;
      end if;
      if W.Pending /= Opposite (W.Dir) then
         W.Dir := W.Pending;
      end if;
      Ahead (W.Segments (1), W.Dir, Next_P, Valid);
      Eating := Valid and then Next_P = W.Food;
      if not Valid or else Occupies (W, Next_P, Ignore_Tail => not Eating) then
         W.Alive := False;
         W.Last_Event := Died;
         if not Has_Escape (W) then
            W.Death_Reason := Trapped;
         elsif Valid then
            W.Death_Reason := Self;
         else
            W.Death_Reason := Wall;
         end if;
      else
         Slide (W.Segments, W.Length, Next_P, Eating);
         W.Last_Event := Moved;
         if Eating then
            if W.Score <= Score_Value'Last - Points_Per_Food then
               W.Score := W.Score + Points_Per_Food;
            end if;
            Place_Food (W);
            W.Last_Event := (if Has_Won (W) then Won else Ate);
         end if;
      end if;
      if W.Turns < Turn_Count'Last then
         W.Turns := W.Turns + 1;
      end if;
      W.Enclosed_Area := Reachable_Free (W);
      Refresh_Bests (W);
      Refresh_Hash (W);
   end Step;

end Snake;
