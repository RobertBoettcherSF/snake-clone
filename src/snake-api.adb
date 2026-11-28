with Snake.Auto;

package body Snake.Api
  with SPARK_Mode
is
   use type I32;

   The_World : World;

   Error_Line_Store : Integer := 0;
   Error_Text       : String (1 .. 240) := [others => ' '];
   Error_Len        : Integer range 0 .. 240 := 0;

   procedure Store_Error (Line : Integer; Text : String) is
      N : constant Integer := Integer'Min (Text'Length, Error_Text'Length);
   begin
      Error_Line_Store := Line;
      Error_Len := N;
      for I in 1 .. N loop
         Error_Text (I) := Text (Text'First + (I - 1));
      end loop;
   end Store_Error;

   function Flag (B : Boolean) return I32 is (if B then 1 else 0);

   function Clamp (V : I32; Lo, Hi : Integer) return Integer is
     (Integer'Max (Lo, Integer'Min (Hi, Integer (V))))
     with Pre => Lo <= Hi, Post => Clamp'Result in Lo .. Hi;

   procedure Init
     (Pellet_Seed    : I32;
      Behaviour_Seed : I32;
      Best_Score     : I32;
      Best_Turns     : I32;
      Best_Length    : I32)
   is
   begin
      Init
        (The_World,
         Clamp (Pellet_Seed, 0, Seed_Value'Last),
         Clamp (Behaviour_Seed, 0, Seed_Value'Last),
         Clamp (Best_Score, 0, Score_Value'Last),
         Clamp (Best_Turns, 0, Turn_Count'Last),
         Clamp (Best_Length, 0, Length_Count'Last));
   end Init;

   procedure Act (Dir : I32) is
   begin
      if Dir in 1 .. 4 then
         Set_Pending (The_World, Dir_Of (Integer (Dir)));
      end if;
   end Act;

   procedure Set_Auto (On : I32) is
   begin
      Set_Auto (The_World, On /= 0);
   end Set_Auto;

   procedure Set_Paused (On : I32) is
   begin
      Set_Paused (The_World, On /= 0);
   end Set_Paused;

   procedure Tick is
   begin
      if The_World.Alive and then not Has_Won (The_World)
        and then not The_World.Paused
      then
         if The_World.Auto_On then
            Snake.Auto.Choose (The_World);
         end if;
         Note_Action (The_World, The_World.Pending, The_World.Auto_On);
      end if;
      Step (The_World);
   end Tick;

   function Score return I32 is (I32 (The_World.Score));
   function Length return I32 is (I32 (The_World.Length));
   function Turns return I32 is (I32 (The_World.Turns));
   function Best_Score return I32 is (I32 (The_World.Best_Score));
   function Best_Turns return I32 is (I32 (The_World.Best_Turns));
   function Best_Length return I32 is (I32 (The_World.Best_Length));
   function Fitness return I32 is
     (I32 (Fitness_Of (The_World.Score, The_World.Turns)));
   function Alive return I32 is (Flag (The_World.Alive));
   function Won return I32 is (Flag (Has_Won (The_World)));
   function Auto_On return I32 is (Flag (The_World.Auto_On));
   function Paused return I32 is (Flag (The_World.Paused));
   function Pellet_Seed return I32 is (I32 (The_World.Pellet_Seed));
   function Behaviour_Seed return I32 is (I32 (The_World.Behaviour_Seed));
   function Interval_Ms return I32 is (I32 (Interval_Ms (The_World)));
   function Grid_Width_Value return I32 is (I32 (Grid_Width));
   function Grid_Height_Value return I32 is (I32 (Grid_Height));

   function Cell (X, Y : I32) return I32 is
   begin
      if X in 1 .. I32 (Grid_Width) and then Y in 1 .. I32 (Grid_Height) then
         return I32 (Cell_Kind'Pos (Cell (The_World, Integer (X), Integer (Y))));
      end if;
      return 0;
   end Cell;

   function Hash return I32 is (I32 (The_World.Hash));
   function Log_Count return I32 is (I32 (The_World.Log_Count));

   function Log_Entry (Index : I32) return I32 is
   begin
      if Index in 1 .. I32 (The_World.Log_Count) then
         return I32 (The_World.Log (Integer (Index)));
      end if;
      return 0;
   end Log_Entry;

   function Log_Cap return I32 is (I32 (Max_Log));
   function Log_Truncated return I32 is (Flag (The_World.Log_Truncated));
   function Last_Event return I32 is
     (I32 (Event_Kind'Pos (The_World.Last_Event)));
   function Error_Line return I32 is (I32 (Error_Line_Store));
   function Error_Length return I32 is (I32 (Error_Len));

   function Error_Char (Index : I32) return I32 is
   begin
      if Index in 1 .. I32 (Error_Len) then
         return I32 (Character'Pos (Error_Text (Integer (Index))));
      end if;
      return 0;
   end Error_Char;

   function Death_Reason return I32 is
     (I32 (Death_Cause'Pos (The_World.Death_Reason)));
   function Enclosed_Area return I32 is (I32 (The_World.Enclosed_Area));

end Snake.Api;
