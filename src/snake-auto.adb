package body Snake.Auto
  with SPARK_Mode
is

   type Occupied_Grid is array (Cell_X, Cell_Y) of Boolean;
   type Dir_Flags is array (Direction) of Boolean;
   type Dir_Path is array (1 .. Grid_Cells) of Direction;
   type Step_Result is (Blocked, Stepped, Ate_Food);

   function On_Cycle (P : Position) return Boolean is
     (P.X /= Omitted_Cell.X or else P.Y /= Omitted_Cell.Y);

   function Cycle_Index (P : Position) return Integer is
      Pair, Base : Integer;
   begin
      --  252-cycle on the 23x11 board, omitting (23,1). Row 1 runs
      --  (1,1)->(22,1); columns 22-23 then ladder through rows 2..11;
      --  columns 21..1 snake up and down rows 2..11 and close at (1,1).
      --  See docs/ALGORITHM.md.
      if P.Y = 1 then
         return P.X - 1;
      end if;
      if P.X >= 22 then
         Pair := (P.Y - 2) / 2;
         Base := 22 + 4 * Pair;
         if P.Y mod 2 = 0 then
            if P.X = 22 then
               return Base;
            else
               return Base + 1;
            end if;
         else
            if P.X = 23 then
               return Base + 2;
            else
               return Base + 3;
            end if;
         end if;
      end if;
      Base := 42 + (21 - P.X) * 10;
      if P.X mod 2 = 1 then
         return Base + (11 - P.Y);
      else
         return Base + (P.Y - 2);
      end if;
   end Cycle_Index;

   function Cycle_Next (P : Position) return Direction is
   begin
      if P.Y = 1 then
         if P.X < 22 then
            return Right;
         else
            return Down;
         end if;
      end if;
      if P.X >= 22 then
         if P.Y mod 2 = 0 then
            if P.X = 22 then
               return Right;
            else
               return Down;
            end if;
         else
            if P.X = 23 then
               return Left;
            elsif P.Y = Grid_Height then
               return Left;
            else
               return Down;
            end if;
         end if;
      end if;
      if P.X mod 2 = 1 then
         if P.Y > 2 then
            return Up;
         elsif P.X = 1 then
            return Up;
         else
            return Left;
         end if;
      else
         if P.Y < Grid_Height then
            return Down;
         else
            return Left;
         end if;
      end if;
   end Cycle_Next;

   function Forward_Dist (From, To : Position) return Integer
     with Pre  => On_Cycle (From) and then On_Cycle (To),
          Post => Forward_Dist'Result in 0 .. Cycle_Cells - 1
   is
      D : constant Integer := Cycle_Index (To) - Cycle_Index (From);
   begin
      return (if D < 0 then D + Cycle_Cells else D);
   end Forward_Dist;

   function In_Forward_Gap
     (Head_P, C, Tail_P : Position; Eating : Boolean) return Boolean
     with Pre => On_Cycle (Head_P) and then On_Cycle (C)
                 and then On_Cycle (Tail_P)
   is
      To_C : constant Integer := Forward_Dist (Head_P, C);
      To_T : constant Integer := Forward_Dist (Head_P, Tail_P);
   begin
      return To_C /= 0 and then (if Eating then To_C < To_T else To_C <= To_T);
   end In_Forward_Gap;

   function Body_Hits
     (Segs : Body_Array; Last : Length_Count; P : Position) return Boolean
   is
   begin
      for I in 1 .. Last loop
         if Segs (I) = P then
            return True;
         end if;
      end loop;
      return False;
   end Body_Hits;

   function Can_Reach_Tail
     (Segs : Body_Array; Len : Body_Length) return Boolean
   is
      Visited : Occupied_Grid := [others => [others => False]];
      Queue   : Cell_Queue with Relaxed_Initialization;
      Head_Q  : Integer := 1;
      Tail_Q  : Integer := 2;
      Cur, Nxt : Position;
      Ok      : Boolean;
   begin
      if Len = Grid_Cells then
         --  The board is full: a just-eaten last pellet, which is a win.
         return True;
      end if;
      Queue (1) := Segs (1);
      Visited (Segs (1).X, Segs (1).Y) := True;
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
            if Ok and then not Visited (Nxt.X, Nxt.Y) then
               if Nxt = Segs (Len) then
                  return True;
               end if;
               if not Body_Hits (Segs, Len - 1, Nxt) then
                  Visited (Nxt.X, Nxt.Y) := True;
                  Queue (Tail_Q) := Nxt;
                  Tail_Q := Tail_Q + 1;
               end if;
            end if;
         end loop;
      end loop;
      return False;
   end Can_Reach_Tail;

   --  Move the head of Segs one step in D, as Snake.Step would.
   procedure Apply_Step
     (Segs   : in out Body_Array;
      Len    : in out Body_Length;
      D      : Direction;
      Food   : Position;
      Result : out Step_Result)
     with Pre  => Len < Grid_Cells,
          Post => Len = (if Result = Ate_Food then Len'Old + 1 else Len'Old)
   is
      Ok     : Boolean;
      Next_P : Position;
   begin
      Result := Blocked;
      Ahead (Segs (1), D, Next_P, Ok);
      if Ok then
         declare
            Ate : constant Boolean := Next_P = Food;
         begin
            if not Body_Hits (Segs, (if Ate then Len else Len - 1), Next_P) then
               Slide (Segs, Len, Next_P, Ate);
               Result := (if Ate then Ate_Food else Stepped);
            end if;
         end;
      end if;
   end Apply_Step;

   function Is_Tail_Safe (W : World; D : Direction) return Boolean
     with Pre => not Has_Won (W)
   is
      Segs   : Body_Array := W.Segments;
      Len    : Body_Length := W.Length;
      Result : Step_Result;
   begin
      if D = Opposite (W.Dir) then
         return False;
      end if;
      Apply_Step (Segs, Len, D, W.Food, Result);
      return Result /= Blocked and then Can_Reach_Tail (Segs, Len);
   end Is_Tail_Safe;

   procedure Pick_Tied
     (W         : in out World;
      Tied      : Dir_Flags;
      Tie_Count : Integer;
      Fallback  : Direction)
   is
      Pick : Integer;
      Seen : Natural := 0;
   begin
      W.Pending := Fallback;
      if Tie_Count <= 1 then
         return;
      end if;
      Next_Random (W.Behaviour_Rng, Tie_Count, Pick);
      for D in Direction loop
         if Tied (D) then
            if Seen = Pick then
               W.Pending := D;
               return;
            end if;
            Seen := Seen + 1;
         end if;
      end loop;
   end Pick_Tied;

   function Cell_In_Gap (W : World; P : Position) return Boolean is
      Head_P : constant Position := W.Segments (1);
      Tail_P : constant Position := W.Segments (W.Length);
   begin
      --  Never jump past the pellet on the cycle. The path may cut across
      --  empty gap cells that still lie at or before the pellet.
      return On_Cycle (Head_P) and then On_Cycle (Tail_P) and then On_Cycle (P)
        and then On_Cycle (W.Food)
        and then In_Forward_Gap (Head_P, P, Tail_P, P = W.Food)
        and then Forward_Dist (Head_P, P) <= Forward_Dist (Head_P, W.Food);
   end Cell_In_Gap;

   --  BFS over empty in-gap cells to the pellet. Path (1 .. Steps) are the
   --  headings from the head; Found is False if the pellet is unreachable.
   procedure Shortest_In_Gap
     (W : World; Path : out Dir_Path; Steps : out Integer; Found : out Boolean)
     with Post => Steps in 0 .. Grid_Cells
   is
      Visited : Occupied_Grid := [others => [others => False]];
      Queue   : Cell_Queue with Relaxed_Initialization;
      Came    : array (Cell_X, Cell_Y) of Direction :=
        [others => [others => Right]];
      Rev     : Dir_Path := [others => Right];
      Head_Q  : Integer := 1;
      Tail_Q  : Integer := 2;
      Start   : constant Position := W.Segments (1);
      Cur, Nxt : Position;
      Ok      : Boolean;
      I       : Integer := 0;
   begin
      Steps := 0;
      Path := [others => Right];
      Found := False;
      if not Cell_In_Gap (W, W.Food) or else Start = W.Food then
         return;
      end if;
      Queue (1) := Start;
      Visited (Start.X, Start.Y) := True;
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
              and then not Occupies (W, Nxt, Ignore_Tail => True)
              and then Cell_In_Gap (W, Nxt)
            then
               Visited (Nxt.X, Nxt.Y) := True;
               Came (Nxt.X, Nxt.Y) := D;
               if Nxt = W.Food then
                  Cur := Nxt;
                  --  The walk back has at most Grid_Cells - 1 steps.
                  for K in 1 .. Grid_Cells loop
                     pragma Loop_Invariant (I = K - 1);
                     exit when Cur = Start;
                     Rev (K) := Came (Cur.X, Cur.Y);
                     Cur := Step_To (Cur, Opposite (Rev (K)));
                     I := K;
                  end loop;
                  Steps := I;
                  for K in 1 .. Steps loop
                     Path (K) := Rev (Steps - K + 1);
                  end loop;
                  Found := True;
                  return;
               end if;
               Queue (Tail_Q) := Nxt;
               Tail_Q := Tail_Q + 1;
            end if;
         end loop;
      end loop;
   end Shortest_In_Gap;

   --  Early game: the shortest in-gap path to the pellet, if it is a safe
   --  first move, worth taking over the cycle, and a virtual run along it
   --  stays tail-safe up to the eat.
   procedure Direct_Move
     (W     : World;
      Safe  : Dir_Flags;
      Found : out Boolean;
      Move  : out Direction)
     with Pre => not Has_Won (W)
   is
      Path   : Dir_Path;
      Steps  : Integer;
      Reached : Boolean;
      Segs   : Body_Array := W.Segments;
      Len    : Body_Length := W.Length;
      Result : Step_Result;
   begin
      Found := False;
      Move := W.Dir;
      Shortest_In_Gap (W, Path, Steps, Reached);
      if not Reached or else Steps < 1 then
         return;
      end if;
      Move := Path (1);
      if Move = Opposite (W.Dir)
        or else not Safe (Move)
        or else (W.Length > Early_Direct_Length
                 and then On_Cycle (W.Segments (1))
                 and then On_Cycle (W.Food)
                 and then Forward_Dist (W.Segments (1), W.Food) < Steps * 2)
      then
         return;
      end if;
      for S in 1 .. Steps loop
         pragma Loop_Invariant (Len = W.Length);
         Apply_Step (Segs, Len, Path (S), W.Food, Result);
         if Result = Blocked or else not Can_Reach_Tail (Segs, Len) then
            return;
         end if;
         if Result = Ate_Food then
            Found := True;
            return;
         end if;
      end loop;
   end Direct_Move;

   --  Take the first safe heading whose next cell is the pellet.
   procedure Take_Safe_Step
     (W : in out World; Safe : Dir_Flags; Taken : out Boolean)
   is
      Next_P : Position;
      Ok     : Boolean;
   begin
      Taken := False;
      for D in Direction loop
         if Safe (D) then
            Ahead (W.Segments (1), D, Next_P, Ok);
            if Ok and then Next_P = W.Food then
               W.Pending := D;
               Taken := True;
               return;
            end if;
         end if;
      end loop;
   end Take_Safe_Step;

   --  Forward-gap shortcuts on the 252-cycle. When the pellet is in the
   --  gap, take the longest jump that does not skip it (fewer turns).
   --  When it is behind the tail, or is the omitted cell, follow the
   --  cycle itself until a safe approach exists. Score beats turns.
   procedure Gap_Move (W : in out World; Safe : Dir_Flags; Done : out Boolean)
   is
      Head_P    : constant Position := W.Segments (1);
      Tail_P    : constant Position := W.Segments (W.Length);
      Food_On   : constant Boolean := On_Cycle (W.Food);
      To_Food, To_Tail : Integer;
      Best_S    : Integer := 0;
      Best_D    : Direction;
      Score     : Integer;
      Tied      : Dir_Flags := [others => False];
      Tie_Count : Integer := 0;
      Next_P    : Position;
      Ok        : Boolean;
   begin
      Done := False;
      if not (On_Cycle (Head_P) and then On_Cycle (Tail_P)) then
         return;
      end if;
      To_Food := (if Food_On then Forward_Dist (Head_P, W.Food) else Cycle_Cells);
      To_Tail := Forward_Dist (Head_P, Tail_P);
      Best_D := Cycle_Next (Head_P);
      for D in Direction loop
         pragma Loop_Invariant (Tie_Count <= Direction'Pos (D));
         if Safe (D) then
            Ahead (Head_P, D, Next_P, Ok);
            if Ok
              and then On_Cycle (Next_P)
              and then In_Forward_Gap (Head_P, Next_P, Tail_P, Next_P = W.Food)
            then
               Score := Forward_Dist (Head_P, Next_P);
               if Food_On and then To_Food < To_Tail
                 and then W.Length < Endgame_Hold_Length
               then
                  --  Strongest safe in-gap shortcut toward food. After the
                  --  hold only Cycle_Next is scored, so a jump cannot
                  --  leave a hole behind the head.
                  Score := (if Score <= To_Food then 10_000 * Score else 0);
               else
                  --  Food is behind or off-cycle: stay on the cycle
                  --  (smallest jump) so skipped cells re-enter cleanly.
                  --  Approaching a neighbour of the omitted pellet is a
                  --  small bonus.
                  Score := (if Score = 1 then 10_000 else 0);
                  if not Food_On
                    and then ((Next_P.X = 22 and then Next_P.Y = 1)
                              or else (Next_P.X = 23 and then Next_P.Y = 2))
                  then
                     Score := Score + 50;
                  end if;
               end if;
               if Score > Best_S then
                  Best_S := Score;
                  Best_D := D;
                  Tied := [others => False];
                  Tied (D) := True;
                  Tie_Count := 1;
               elsif Score = Best_S and then Score > 0 then
                  Tied (D) := True;
                  Tie_Count := Tie_Count + 1;
               end if;
            end if;
         end if;
      end loop;
      if Best_S > 0 then
         Pick_Tied (W, Tied, Tie_Count, Best_D);
         Done := True;
      end if;
   end Gap_Move;

   procedure Choose (W : in out World) is
      Safe   : constant Dir_Flags := [for D in Direction => Is_Tail_Safe (W, D)];
      Head_P : constant Position := W.Segments (1);
      Next_P : Position;
      Ok     : Boolean;
      Done   : Boolean;
      Move   : Direction;
   begin
      --  0. After the hold: eat a tail-safe adjacent pellet that sits
      --     behind the head (not in the forward gap). In-gap side
      --     neighbours are left alone so a jump cannot punch a hole.
      --     Is_Tail_Safe already refuses a 180-degree turn and requires
      --     that the new head can still reach the new tail.
      if W.Length >= Endgame_Hold_Length and then not Cell_In_Gap (W, W.Food)
      then
         Take_Safe_Step (W, Safe, Done);
         if Done then
            return;
         end if;
      end if;

      --  1. Before the hold: a shortest path inside the forward gap
      --     keeps the body a forward cycle set so mid-game gap play still
      --     works. After the hold, jumps are refused so no new holes open.
      if W.Length < Endgame_Hold_Length then
         Direct_Move (W, Safe, Done, Move);
         if Done then
            W.Pending := Move;
            return;
         end if;
      end if;

      --  2. One-off onto the omitted cell when the head is adjacent and
      --     the step is tail-safe (always, when it is the last empty cell
      --     and the eat fills the board).
      if not On_Cycle (W.Food) then
         Take_Safe_Step (W, Safe, Done);
         if Done then
            return;
         end if;
      end if;

      --  3. Head is off the cycle (just ate the omitted cell mid-game):
      --     step back onto a tail-safe cycle neighbour.
      if not On_Cycle (Head_P) then
         for D in Direction loop
            if Safe (D) then
               Ahead (Head_P, D, Next_P, Ok);
               if Ok and then On_Cycle (Next_P) then
                  W.Pending := D;
                  return;
               end if;
            end if;
         end loop;
      end if;

      --  4. Forward-gap shortcuts.
      Gap_Move (W, Safe, Done);
      if Done then
         return;
      end if;

      --  5. Minimal fallback if no gap move was tail-safe.
      if On_Cycle (Head_P) and then Safe (Cycle_Next (Head_P)) then
         W.Pending := Cycle_Next (Head_P);
         return;
      end if;
      for D in Direction loop
         if Safe (D) then
            W.Pending := D;
            return;
         end if;
      end loop;
      for D in Direction loop
         if not Immediate_Fatal (W, D) then
            W.Pending := D;
            return;
         end if;
      end loop;
      W.Pending := W.Dir;
   end Choose;

end Snake.Auto;
