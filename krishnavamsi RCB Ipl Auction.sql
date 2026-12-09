/* =====================================================================
   RCB IPL STRATEGY — STUDENT ANSWER TEMPLATE
   Submitted By: Chellapilla Krishnavamsi
   ===================================================================== */

USE ipl;


/* =====================================================================
   OBJECTIVE QUESTIONS
   ===================================================================== */

-- O1.
-- List the different dtypes of columns in table "ball_by_ball" (using
-- information schema)

Select
    Column_Name, 
    Data_type
From information_schema.columns
Where Table_Name = 'ball_by_ball';


-- O2.
-- What is the total number of runs scored in 1st season by RCB (bonus: also
-- include the extra runs using the extra runs table)
-- Note: In the provided dataset, the Season table lists 2008-2016 (Season_Id 1-9),
-- while the Matches table contains match-level records starting from Season_Id = 6 (2013).
-- The query below calculates RCB's total runs (bat + extras) in the earliest available
-- season in the Matches table (Season_Id = 6, Year 2013).

WITH rcb_team AS (
    SELECT Team_Id
    FROM Team
    WHERE Team_Name = 'Royal Challengers Bangalore'
),
earliest_season AS (
    SELECT MIN(Season_Id) AS first_season_id
    FROM Matches
)
SELECT 
    s.Season_Year,
    SUM(COALESCE(bb.Runs_Scored, 0)) AS bat_runs,
    SUM(COALESCE(er.Extra_Runs, 0)) AS extra_runs,
    SUM(COALESCE(bb.Runs_Scored, 0) + COALESCE(er.Extra_Runs, 0)) AS total_runs_with_extras
FROM Ball_by_Ball bb
JOIN Matches m ON bb.Match_Id = m.Match_Id
JOIN Season s ON m.Season_Id = s.Season_Id
LEFT JOIN Extra_Runs er 
    ON bb.Match_Id = er.Match_Id
   AND bb.Innings_No = er.Innings_No
   AND bb.Over_Id = er.Over_Id
   AND bb.Ball_Id = er.Ball_Id
WHERE bb.Team_Batting = (SELECT Team_Id FROM rcb_team)
  AND m.Season_Id = (SELECT first_season_id FROM earliest_season)
GROUP BY s.Season_Year;


-- O3.
-- How many players were more than the age of 25 during season 2014?

WITH season_2014_matches AS (
    SELECT m.Match_Id, m.Match_Date
    FROM Matches m
    JOIN Season s ON m.Season_Id = s.Season_Id
    WHERE s.Season_Year = 2014
),
player_last_match_2014 AS (
    SELECT 
        pm.Player_Id,
        MAX(m.Match_Date) AS last_match_date
    FROM Player_Match pm
    JOIN season_2014_matches m ON pm.Match_Id = m.Match_Id
    GROUP BY pm.Player_Id
)
SELECT 
    COUNT(*) AS players_above_25_in_2014
FROM player_last_match_2014 plm
JOIN Player p ON plm.Player_Id = p.Player_Id
WHERE TIMESTAMPDIFF(YEAR, p.DOB, plm.last_match_date) > 25;


-- O4.
-- How many matches did RCB win in 2013?

SELECT 
    COUNT(*) AS matches_won_by_rcb_in_2013
FROM Matches m
JOIN Season s ON m.Season_Id = s.Season_Id
WHERE s.Season_Year = 2013
  AND m.Match_Winner = (
      SELECT Team_Id 
      FROM Team 
      WHERE Team_Name = 'Royal Challengers Bangalore'
  );


-- O5.
-- List the top 10 players according to their strike rate in the last 4
-- seasons
-- Note: In cricket, wides (Extra_Type_Id = 2) do not count as legal balls faced by the striker,
-- whereas no-balls, byes, and leg-byes do count as balls faced.

WITH recent_seasons AS (
    SELECT MAX(Season_Year) - 3 AS start_year
    FROM Season
),
legal_balls_faced AS (
    SELECT 
        bb.Striker AS Player_Id,
        SUM(COALESCE(bb.Runs_Scored, 0)) AS total_runs,
        COUNT(*) AS balls_faced
    FROM Ball_by_Ball bb
    JOIN Matches m ON bb.Match_Id = m.Match_Id
    JOIN Season s ON m.Season_Id = s.Season_Id
    LEFT JOIN Extra_Runs er 
        ON bb.Match_Id = er.Match_Id
       AND bb.Innings_No = er.Innings_No
       AND bb.Over_Id = er.Over_Id
       AND bb.Ball_Id = er.Ball_Id
    LEFT JOIN Extra_Type et ON er.Extra_Type_Id = et.Extra_Id
    WHERE s.Season_Year >= (SELECT start_year FROM recent_seasons)
      AND (et.Extra_Name IS NULL OR LOWER(et.Extra_Name) <> 'wides')
    GROUP BY bb.Striker
)
SELECT 
    p.Player_Id,
    p.Player_Name,
    lbf.total_runs,
    lbf.balls_faced,
    ROUND(100.0 * lbf.total_runs / lbf.balls_faced, 2) AS strike_rate
FROM legal_balls_faced lbf
JOIN Player p ON lbf.Player_Id = p.Player_Id
ORDER BY strike_rate DESC
LIMIT 10;


-- O6.
-- What are the average runs scored by each batsman considering all the
-- seasons?

WITH batsman_runs AS (
    SELECT 
        bb.Striker AS Player_Id,
        SUM(COALESCE(bb.Runs_Scored, 0)) AS total_runs
    FROM Ball_by_Ball bb
    GROUP BY bb.Striker
),
batsman_dismissals AS (
    SELECT 
        wt.Player_Out AS Player_Id,
        COUNT(*) AS times_out
    FROM Wicket_Taken wt
    JOIN Out_Type ot ON wt.Kind_Out = ot.Out_Id
    WHERE LOWER(ot.Out_Name) NOT IN ('retired hurt')
    GROUP BY wt.Player_Out
)
SELECT 
    p.Player_Id,
    p.Player_Name,
    br.total_runs,
    COALESCE(bd.times_out, 0) AS times_out,
    ROUND(
        CASE 
            WHEN COALESCE(bd.times_out, 0) = 0 THEN br.total_runs
            ELSE 1.0 * br.total_runs / bd.times_out
        END, 2
    ) AS batting_average
FROM batsman_runs br
JOIN Player p ON br.Player_Id = p.Player_Id
LEFT JOIN batsman_dismissals bd ON br.Player_Id = bd.Player_Id
ORDER BY batting_average DESC;


-- O7.
-- What are the average wickets taken by each bowler considering all the
-- seasons?
-- Fix: Includes seasons where a bowler bowled deliveries even if they took 0 wickets.

WITH bowler_seasons AS (
    SELECT DISTINCT 
        bb.Bowler AS Player_Id,
        m.Season_Id
    FROM Ball_by_Ball bb
    JOIN Matches m ON bb.Match_Id = m.Match_Id
),
bowler_season_wickets AS (
    SELECT 
        bb.Bowler AS Player_Id,
        m.Season_Id,
        COUNT(*) AS wickets_in_season
    FROM Wicket_Taken wt
    JOIN Out_Type ot ON wt.Kind_Out = ot.Out_Id
    JOIN Matches m ON wt.Match_Id = m.Match_Id
    JOIN Ball_by_Ball bb 
        ON bb.Match_Id = wt.Match_Id
       AND bb.Innings_No = wt.Innings_No
       AND bb.Over_Id = wt.Over_Id
       AND bb.Ball_Id = wt.Ball_Id
    WHERE LOWER(ot.Out_Name) IN (
        'caught', 'bowled', 'lbw', 'stumped', 'caught and bowled', 'hit wicket'
    )
    GROUP BY bb.Bowler, m.Season_Id
)
SELECT 
    p.Player_Id,
    p.Player_Name,
    COUNT(bs.Season_Id) AS seasons_bowled,
    SUM(COALESCE(bsw.wickets_in_season, 0)) AS total_wickets,
    ROUND(AVG(COALESCE(bsw.wickets_in_season, 0)), 2) AS avg_wickets_per_season
FROM bowler_seasons bs
JOIN Player p ON bs.Player_Id = p.Player_Id
LEFT JOIN bowler_season_wickets bsw 
    ON bs.Player_Id = bsw.Player_Id
   AND bs.Season_Id = bsw.Season_Id
GROUP BY p.Player_Id, p.Player_Name
ORDER BY avg_wickets_per_season DESC, total_wickets DESC;


-- O8.
-- List all the players who have average runs scored greater than the overall
-- average and who have taken wickets greater than the overall average

WITH batsman_runs AS (
    SELECT 
        bb.Striker AS Player_Id,
        SUM(COALESCE(bb.Runs_Scored, 0)) AS total_runs
    FROM Ball_by_Ball bb
    GROUP BY bb.Striker
),
batsman_dismissals AS (
    SELECT 
        wt.Player_Out AS Player_Id,
        COUNT(*) AS times_out
    FROM Wicket_Taken wt
    JOIN Out_Type ot ON wt.Kind_Out = ot.Out_Id
    WHERE LOWER(ot.Out_Name) NOT IN ('retired hurt')
    GROUP BY wt.Player_Out
),
batting_avg AS (
    SELECT 
        br.Player_Id,
        ROUND(
            CASE 
                WHEN COALESCE(bd.times_out, 0) = 0 THEN br.total_runs
                ELSE 1.0 * br.total_runs / bd.times_out
            END, 2
        ) AS batting_avg
    FROM batsman_runs br
    LEFT JOIN batsman_dismissals bd ON br.Player_Id = bd.Player_Id
),
overall_batting_avg AS (
    SELECT AVG(batting_avg) AS avg_bat FROM batting_avg
),
bowler_wickets AS (
    SELECT 
        bb.Bowler AS Player_Id,
        COUNT(*) AS total_wickets
    FROM Wicket_Taken wt
    JOIN Out_Type ot ON wt.Kind_Out = ot.Out_Id
    JOIN Ball_by_Ball bb 
        ON bb.Match_Id = wt.Match_Id
       AND bb.Innings_No = wt.Innings_No
       AND bb.Over_Id = wt.Over_Id
       AND bb.Ball_Id = wt.Ball_Id
    WHERE LOWER(ot.Out_Name) IN (
        'caught', 'bowled', 'lbw', 'stumped', 'caught and bowled', 'hit wicket'
    )
    GROUP BY bb.Bowler
),
overall_wickets_avg AS (
    SELECT AVG(total_wickets) AS avg_wkts FROM bowler_wickets
)
SELECT 
    p.Player_Id,
    p.Player_Name,
    ba.batting_avg,
    bw.total_wickets
FROM batting_avg ba
JOIN bowler_wickets bw ON ba.Player_Id = bw.Player_Id
JOIN Player p ON p.Player_Id = ba.Player_Id
CROSS JOIN overall_batting_avg oba
CROSS JOIN overall_wickets_avg owa
WHERE ba.batting_avg > oba.avg_bat
  AND bw.total_wickets > owa.avg_wkts
ORDER BY ba.batting_avg DESC, bw.total_wickets DESC;


-- O9.
-- Create a table rcb_record table that shows the wins and losses of RCB in an
-- individual venue.

DROP TABLE IF EXISTS rcb_record;

CREATE TABLE rcb_record AS
WITH rcb AS (
    SELECT Team_Id
    FROM Team
    WHERE Team_Name = 'Royal Challengers Bangalore'
)
SELECT 
    m.Venue_Id,
    v.Venue_Name,
    COUNT(*) AS total_matches,
    SUM(CASE WHEN m.Match_Winner = (SELECT Team_Id FROM rcb) THEN 1 ELSE 0 END) AS win_count,
    SUM(CASE WHEN m.Match_Winner IS NOT NULL AND m.Match_Winner <> (SELECT Team_Id FROM rcb) THEN 1 ELSE 0 END) AS loss_count,
    SUM(CASE WHEN m.Match_Winner IS NULL THEN 1 ELSE 0 END) AS no_result_count
FROM Matches m
JOIN Venue v ON m.Venue_Id = v.Venue_Id
WHERE m.Team_1 = (SELECT Team_Id FROM rcb)
   OR m.Team_2 = (SELECT Team_Id FROM rcb)
GROUP BY m.Venue_Id, v.Venue_Name;

SELECT * FROM rcb_record ORDER BY total_matches DESC, win_count DESC;


-- O10.
-- What is the impact of bowling style on wickets taken?

WITH style_wickets AS (
    SELECT 
        bs.Bowling_Id AS bowling_style_id,
        bs.Bowling_skill AS bowling_style,
        COUNT(*) AS total_wickets
    FROM Wicket_Taken wt
    JOIN Out_Type ot ON wt.Kind_Out = ot.Out_Id
    JOIN Ball_by_Ball bb 
        ON bb.Match_Id = wt.Match_Id
       AND bb.Innings_No = wt.Innings_No
       AND bb.Over_Id = wt.Over_Id
       AND bb.Ball_Id = wt.Ball_Id
    JOIN Player p ON bb.Bowler = p.Player_Id
    JOIN Bowling_Style bs ON p.Bowling_skill = bs.Bowling_Id
    WHERE LOWER(ot.Out_Name) IN (
        'caught', 'bowled', 'lbw', 'stumped', 'caught and bowled', 'hit wicket'
    )
    GROUP BY bs.Bowling_Id, bs.Bowling_skill
),
style_balls AS (
    SELECT 
        bs.Bowling_Id AS bowling_style_id,
        COUNT(*) AS deliveries_bowled
    FROM Ball_by_Ball bb
    JOIN Player p ON bb.Bowler = p.Player_Id
    JOIN Bowling_Style bs ON p.Bowling_skill = bs.Bowling_Id
    GROUP BY bs.Bowling_Id
)
SELECT 
    sw.bowling_style_id,
    sw.bowling_style,
    sw.total_wickets,
    sb.deliveries_bowled,
    ROUND(100.0 * sw.total_wickets / SUM(sw.total_wickets) OVER (), 2) AS wicket_share_pct,
    ROUND(1.0 * sb.deliveries_bowled / sw.total_wickets, 2) AS bowling_strike_rate
FROM style_wickets sw
JOIN style_balls sb ON sw.bowling_style_id = sb.bowling_style_id
ORDER BY sw.total_wickets DESC;


-- O11.
-- Write the SQL query to provide a status of whether the performance of the
-- team is better than the previous year's performance on the basis of the
-- number of runs scored by the team in the season and the number of
-- wickets taken

WITH team_season_runs AS (
    SELECT 
        bb.Team_Batting AS Team_Id,
        m.Season_Id,
        SUM(COALESCE(bb.Runs_Scored, 0) + COALESCE(er.Extra_Runs, 0)) AS total_runs
    FROM Ball_by_Ball bb
    JOIN Matches m ON bb.Match_Id = m.Match_Id
    LEFT JOIN Extra_Runs er 
        ON bb.Match_Id = er.Match_Id
       AND bb.Innings_No = er.Innings_No
       AND bb.Over_Id = er.Over_Id
       AND bb.Ball_Id = er.Ball_Id
    GROUP BY bb.Team_Batting, m.Season_Id
),
team_season_wickets AS (
    SELECT 
        bb.Team_Bowling AS Team_Id,
        m.Season_Id,
        COUNT(*) AS total_wickets
    FROM Wicket_Taken wt
    JOIN Ball_by_Ball bb 
        ON bb.Match_Id = wt.Match_Id
       AND bb.Innings_No = wt.Innings_No
       AND bb.Over_Id = wt.Over_Id
       AND bb.Ball_Id = wt.Ball_Id
    JOIN Matches m ON wt.Match_Id = m.Match_Id
    GROUP BY bb.Team_Bowling, m.Season_Id
),
comparative_data AS (
    SELECT 
        r.Team_Id,
        t.Team_Name,
        s.Season_Year,
        r.total_runs,
        w.total_wickets,
        LAG(s.Season_Year) OVER (PARTITION BY r.Team_Id ORDER BY s.Season_Year) AS prev_year,
        LAG(r.total_runs) OVER (PARTITION BY r.Team_Id ORDER BY s.Season_Year) AS py_total_runs,
        LAG(w.total_wickets) OVER (PARTITION BY r.Team_Id ORDER BY s.Season_Year) AS py_total_wickets
    FROM team_season_runs r
    JOIN team_season_wickets w 
        ON r.Team_Id = w.Team_Id
       AND r.Season_Id = w.Season_Id
    JOIN Team t ON r.Team_Id = t.Team_Id
    JOIN Season s ON r.Season_Id = s.Season_Id
)
SELECT 
    Team_Id,
    Team_Name,
    Season_Year,
    total_runs,
    py_total_runs,
    total_wickets,
    py_total_wickets,
    CASE 
        WHEN total_runs > py_total_runs AND total_wickets > py_total_wickets THEN 'Improved'
        WHEN total_runs < py_total_runs AND total_wickets < py_total_wickets THEN 'Decreased'
        WHEN total_runs = py_total_runs AND total_wickets = py_total_wickets THEN 'No Change'
        ELSE 'Mixed'
    END AS performance_status
FROM comparative_data
WHERE py_total_runs IS NOT NULL
  AND py_total_wickets IS NOT NULL;


-- O12.
-- Can you derive more KPIs for the team strategy?

-- KPI 1: Average Runs Scored per Match (Batting Output)
WITH team_match_runs AS (
    SELECT 
        bb.Match_Id,
        SUM(COALESCE(bb.Runs_Scored, 0) + COALESCE(er.Extra_Runs, 0)) AS match_runs
    FROM Ball_by_Ball bb
    JOIN Team t ON bb.Team_Batting = t.Team_Id
    LEFT JOIN Extra_Runs er 
        ON bb.Match_Id = er.Match_Id
       AND bb.Innings_No = er.Innings_No
       AND bb.Over_Id = er.Over_Id
       AND bb.Ball_Id = er.Ball_Id
    WHERE t.Team_Name = 'Royal Challengers Bangalore'
    GROUP BY bb.Match_Id
)
SELECT ROUND(AVG(match_runs), 2) AS rcb_avg_runs_per_match
FROM team_match_runs;

-- KPI 2: Average Wickets Taken per Match (Bowling Penetration)
WITH team_match_wickets AS (
    SELECT 
        bb.Match_Id,
        COUNT(*) AS match_wickets
    FROM Wicket_Taken wt
    JOIN Ball_by_Ball bb 
        ON wt.Match_Id = bb.Match_Id
       AND wt.Innings_No = bb.Innings_No
       AND wt.Over_Id = bb.Over_Id
       AND wt.Ball_Id = bb.Ball_Id
    JOIN Team t ON bb.Team_Bowling = t.Team_Id
    WHERE t.Team_Name = 'Royal Challengers Bangalore'
    GROUP BY bb.Match_Id
)
SELECT ROUND(AVG(match_wickets), 2) AS rcb_avg_wickets_per_match
FROM team_match_wickets;

-- KPI 3: Top-3 Batting Dependency Index (% of Team Bat Runs from Top 3 Scorers)
WITH rcb_batter_runs AS (
    SELECT 
        bb.Striker,
        p.Player_Name,
        SUM(COALESCE(bb.Runs_Scored, 0)) AS runs
    FROM Ball_by_Ball bb
    JOIN Team t ON bb.Team_Batting = t.Team_Id
    JOIN Player p ON bb.Striker = p.Player_Id
    WHERE t.Team_Name = 'Royal Challengers Bangalore'
    GROUP BY bb.Striker, p.Player_Name
),
ranked_batters AS (
    SELECT *, DENSE_RANK() OVER (ORDER BY runs DESC) AS rnk
    FROM rcb_batter_runs
)
SELECT 
    ROUND(
        100.0 * SUM(CASE WHEN rnk <= 3 THEN runs ELSE 0 END) / SUM(runs), 2
    ) AS top_3_dependency_pct
FROM ranked_batters;

-- KPI 4: Death Overs (Overs 16-20) Batting Run Rate & Bowling Economy
SELECT 
    'Batting (Overs 16-20)' AS phase,
    ROUND(
        6.0 * SUM(COALESCE(bb.Runs_Scored, 0) + COALESCE(er.Extra_Runs, 0)) /
        SUM(CASE WHEN et.Extra_Name IS NULL OR LOWER(et.Extra_Name) NOT IN ('wides', 'noballs') THEN 1 ELSE 0 END),
        2
    ) AS run_rate_or_economy
FROM Ball_by_Ball bb
JOIN Team t ON bb.Team_Batting = t.Team_Id
LEFT JOIN Extra_Runs er 
    ON bb.Match_Id = er.Match_Id
   AND bb.Innings_No = er.Innings_No
   AND bb.Over_Id = er.Over_Id
   AND bb.Ball_Id = er.Ball_Id
LEFT JOIN Extra_Type et ON er.Extra_Type_Id = et.Extra_Id
WHERE t.Team_Name = 'Royal Challengers Bangalore'
  AND bb.Over_Id BETWEEN 16 AND 20
UNION ALL
SELECT 
    'Bowling (Overs 16-20)' AS phase,
    ROUND(
        6.0 * SUM(COALESCE(bb.Runs_Scored, 0) + COALESCE(er.Extra_Runs, 0)) /
        SUM(CASE WHEN et.Extra_Name IS NULL OR LOWER(et.Extra_Name) NOT IN ('wides', 'noballs') THEN 1 ELSE 0 END),
        2
    ) AS run_rate_or_economy
FROM Ball_by_Ball bb
JOIN Team t ON bb.Team_Bowling = t.Team_Id
LEFT JOIN Extra_Runs er 
    ON bb.Match_Id = er.Match_Id
   AND bb.Innings_No = er.Innings_No
   AND bb.Over_Id = er.Over_Id
   AND bb.Ball_Id = er.Ball_Id
LEFT JOIN Extra_Type et ON er.Extra_Type_Id = et.Extra_Id
WHERE t.Team_Name = 'Royal Challengers Bangalore'
  AND bb.Over_Id BETWEEN 16 AND 20;


-- O13.
-- Using SQL, write a query to find out the average wickets taken by each
-- bowler in each venue. Also, rank bowlers within each venue based on their
-- average wickets.
-- Fix: Denominator counts all matches in which the bowler bowled at that venue,
-- including 0-wicket matches.

WITH bowler_venue_matches AS (
    SELECT 
        bb.Bowler AS Player_Id,
        m.Venue_Id,
        COUNT(DISTINCT bb.Match_Id) AS matches_bowled
    FROM Ball_by_Ball bb
    JOIN Matches m ON bb.Match_Id = m.Match_Id
    GROUP BY bb.Bowler, m.Venue_Id
),
bowler_venue_wickets AS (
    SELECT 
        bb.Bowler AS Player_Id,
        m.Venue_Id,
        COUNT(*) AS total_wickets
    FROM Wicket_Taken wt
    JOIN Out_Type ot ON wt.Kind_Out = ot.Out_Id
    JOIN Matches m ON wt.Match_Id = m.Match_Id
    JOIN Ball_by_Ball bb 
        ON bb.Match_Id = wt.Match_Id
       AND bb.Innings_No = wt.Innings_No
       AND bb.Over_Id = wt.Over_Id
       AND bb.Ball_Id = wt.Ball_Id
    WHERE LOWER(ot.Out_Name) IN (
        'caught', 'bowled', 'lbw', 'stumped', 'caught and bowled', 'hit wicket'
    )
    GROUP BY bb.Bowler, m.Venue_Id
),
bowler_venue_stats AS (
    SELECT 
        v.Venue_Id,
        v.Venue_Name,
        p.Player_Id,
        p.Player_Name,
        bvm.matches_bowled,
        COALESCE(bvw.total_wickets, 0) AS total_wickets,
        ROUND(1.0 * COALESCE(bvw.total_wickets, 0) / bvm.matches_bowled, 2) AS avg_wickets_per_match
    FROM bowler_venue_matches bvm
    JOIN Venue v ON bvm.Venue_Id = v.Venue_Id
    JOIN Player p ON bvm.Player_Id = p.Player_Id
    LEFT JOIN bowler_venue_wickets bvw 
        ON bvm.Player_Id = bvw.Player_Id
       AND bvm.Venue_Id = bvw.Venue_Id
    WHERE bvm.matches_bowled >= 5
)
SELECT 
    Venue_Name,
    Player_Name,
    matches_bowled,
    total_wickets,
    avg_wickets_per_match,
    DENSE_RANK() OVER (PARTITION BY Venue_Id ORDER BY avg_wickets_per_match DESC) AS venue_rank
FROM bowler_venue_stats
ORDER BY Venue_Name, venue_rank, total_wickets DESC;


-- O14.
-- Which of the given players have consistently performed well in past
-- seasons? (will you use any visualization to solve the problem)
-- Fix: Evaluates multi-season participation (>= 3 seasons), seasonal average,
-- and standard deviation (lower STDDEV = higher consistency).
-- Visualization: Multi-line trend chart across seasons or scatter plot (Avg Runs/Wickets vs. StdDev).

-- Part A: Consistent Batsmen
WITH season_batting AS (
    SELECT 
        bb.Striker AS Player_Id,
        p.Player_Name,
        s.Season_Year,
        SUM(COALESCE(bb.Runs_Scored, 0)) AS season_runs
    FROM Ball_by_Ball bb
    JOIN Matches m ON bb.Match_Id = m.Match_Id
    JOIN Season s ON m.Season_Id = s.Season_Id
    JOIN Player p ON bb.Striker = p.Player_Id
    GROUP BY bb.Striker, p.Player_Name, s.Season_Year
)
SELECT 
    Player_Id,
    Player_Name,
    COUNT(Season_Year) AS seasons_played,
    SUM(season_runs) AS total_runs,
    ROUND(AVG(season_runs), 2) AS avg_runs_per_season,
    ROUND(STDDEV_SAMP(season_runs), 2) AS stddev_runs
FROM season_batting
GROUP BY Player_Id, Player_Name
HAVING COUNT(Season_Year) >= 3
   AND AVG(season_runs) >= 250
ORDER BY avg_runs_per_season DESC, stddev_runs ASC;

-- Part B: Consistent Bowlers
WITH bowler_seasons AS (
    SELECT DISTINCT 
        bb.Bowler AS Player_Id,
        m.Season_Id
    FROM Ball_by_Ball bb
    JOIN Matches m ON bb.Match_Id = m.Match_Id
),
season_bowling AS (
    SELECT 
        bs.Player_Id,
        p.Player_Name,
        s.Season_Year,
        COUNT(wt.Match_Id) AS season_wickets
    FROM bowler_seasons bs
    JOIN Player p ON bs.Player_Id = p.Player_Id
    JOIN Season s ON bs.Season_Id = s.Season_Id
    LEFT JOIN Matches m ON bs.Season_Id = m.Season_Id
    LEFT JOIN Ball_by_Ball bb 
        ON bb.Match_Id = m.Match_Id
       AND bb.Bowler = bs.Player_Id
    LEFT JOIN Wicket_Taken wt 
        ON wt.Match_Id = bb.Match_Id
       AND wt.Innings_No = bb.Innings_No
       AND wt.Over_Id = bb.Over_Id
       AND wt.Ball_Id = bb.Ball_Id
    LEFT JOIN Out_Type ot ON wt.Kind_Out = ot.Out_Id
       AND LOWER(ot.Out_Name) IN ('caught', 'bowled', 'lbw', 'stumped', 'caught and bowled', 'hit wicket')
    GROUP BY bs.Player_Id, p.Player_Name, s.Season_Year
)
SELECT 
    Player_Id,
    Player_Name,
    COUNT(Season_Year) AS seasons_bowled,
    SUM(season_wickets) AS total_wickets,
    ROUND(AVG(season_wickets), 2) AS avg_wickets_per_season,
    ROUND(STDDEV_SAMP(season_wickets), 2) AS stddev_wickets
FROM season_bowling
GROUP BY Player_Id, Player_Name
HAVING COUNT(Season_Year) >= 3
   AND AVG(season_wickets) >= 10
ORDER BY avg_wickets_per_season DESC, stddev_wickets ASC;


-- O15.
-- Are there players whose performance is more suited to specific venues or
-- conditions? (how would you present this using charts?)
-- Visualization: Heatmap (Player vs. Venue metric) or Grouped Bar Chart (Venue Avg vs. Overall Avg).

-- Part A: Venue-Specialist Batsmen (Venue Avg vs Overall Avg, min 5 matches at venue)
WITH batsman_venue AS (
    SELECT 
        bb.Striker AS Player_Id,
        p.Player_Name,
        v.Venue_Id,
        v.Venue_Name,
        COUNT(DISTINCT bb.Match_Id) AS matches_at_venue,
        SUM(COALESCE(bb.Runs_Scored, 0)) AS venue_runs,
        ROUND(1.0 * SUM(COALESCE(bb.Runs_Scored, 0)) / COUNT(DISTINCT bb.Match_Id), 2) AS venue_avg_runs
    FROM Ball_by_Ball bb
    JOIN Matches m ON bb.Match_Id = m.Match_Id
    JOIN Venue v ON m.Venue_Id = v.Venue_Id
    JOIN Player p ON bb.Striker = p.Player_Id
    GROUP BY bb.Striker, p.Player_Name, v.Venue_Id, v.Venue_Name
),
batsman_overall AS (
    SELECT 
        Player_Id,
        ROUND(1.0 * SUM(venue_runs) / SUM(matches_at_venue), 2) AS overall_avg_runs
    FROM batsman_venue
    GROUP BY Player_Id
),
ranked_batsman_venue AS (
    SELECT 
        bv.*,
        bo.overall_avg_runs,
        ROUND(bv.venue_avg_runs - bo.overall_avg_runs, 2) AS venue_uplift,
        DENSE_RANK() OVER (PARTITION BY bv.Player_Id ORDER BY (bv.venue_avg_runs - bo.overall_avg_runs) DESC) AS rnk
    FROM batsman_venue bv
    JOIN batsman_overall bo ON bv.Player_Id = bo.Player_Id
    WHERE bv.matches_at_venue >= 5
)
SELECT 
    Player_Name,
    Venue_Name,
    matches_at_venue,
    venue_runs,
    venue_avg_runs,
    overall_avg_runs,
    venue_uplift
FROM ranked_batsman_venue
WHERE rnk = 1
  AND venue_uplift > 5
ORDER BY venue_uplift DESC;

-- Part B: Venue-Specialist Bowlers (includes 0-wicket matches at venue, min 5 matches)
WITH bowler_venue_matches AS (
    SELECT 
        bb.Bowler AS Player_Id,
        m.Venue_Id,
        COUNT(DISTINCT bb.Match_Id) AS matches_at_venue
    FROM Ball_by_Ball bb
    JOIN Matches m ON bb.Match_Id = m.Match_Id
    GROUP BY bb.Bowler, m.Venue_Id
),
bowler_venue_wickets AS (
    SELECT 
        bb.Bowler AS Player_Id,
        m.Venue_Id,
        COUNT(*) AS venue_wickets
    FROM Wicket_Taken wt
    JOIN Out_Type ot ON wt.Kind_Out = ot.Out_Id
    JOIN Matches m ON wt.Match_Id = m.Match_Id
    JOIN Ball_by_Ball bb 
        ON bb.Match_Id = wt.Match_Id
       AND bb.Innings_No = wt.Innings_No
       AND bb.Over_Id = wt.Over_Id
       AND bb.Ball_Id = wt.Ball_Id
    WHERE LOWER(ot.Out_Name) IN (
        'caught', 'bowled', 'lbw', 'stumped', 'caught and bowled', 'hit wicket'
    )
    GROUP BY bb.Bowler, m.Venue_Id
),
bowler_venue AS (
    SELECT 
        bvm.Player_Id,
        p.Player_Name,
        v.Venue_Id,
        v.Venue_Name,
        bvm.matches_at_venue,
        COALESCE(bvw.venue_wickets, 0) AS venue_wickets,
        ROUND(1.0 * COALESCE(bvw.venue_wickets, 0) / bvm.matches_at_venue, 2) AS venue_avg_wickets
    FROM bowler_venue_matches bvm
    JOIN Venue v ON bvm.Venue_Id = v.Venue_Id
    JOIN Player p ON bvm.Player_Id = p.Player_Id
    LEFT JOIN bowler_venue_wickets bvw 
        ON bvm.Player_Id = bvw.Player_Id
       AND bvm.Venue_Id = bvw.Venue_Id
),
bowler_overall AS (
    SELECT 
        Player_Id,
        ROUND(1.0 * SUM(venue_wickets) / SUM(matches_at_venue), 2) AS overall_avg_wickets
    FROM bowler_venue
    GROUP BY Player_Id
),
ranked_bowler_venue AS (
    SELECT 
        bv.*,
        bo.overall_avg_wickets,
        ROUND(bv.venue_avg_wickets - bo.overall_avg_wickets, 2) AS venue_uplift,
        DENSE_RANK() OVER (PARTITION BY bv.Player_Id ORDER BY (bv.venue_avg_wickets - bo.overall_avg_wickets) DESC) AS rnk
    FROM bowler_venue bv
    JOIN bowler_overall bo ON bv.Player_Id = bo.Player_Id
    WHERE bv.matches_at_venue >= 5
)
SELECT 
    Player_Name,
    Venue_Name,
    matches_at_venue,
    venue_wickets,
    venue_avg_wickets,
    overall_avg_wickets,
    venue_uplift
FROM ranked_bowler_venue
WHERE rnk = 1
  AND venue_uplift > 0.25
ORDER BY venue_uplift DESC;


/* =====================================================================
   SUBJECTIVE QUESTIONS
   ===================================================================== */

-- S1.
-- How does the toss decision affect the result of the match? (which
-- visualizations could be used to present your answer better) And is the
-- impact limited to only specific venues?
-- Visualizations:
--   1. Stacked Bar Chart comparing Win % when batting first vs. fielding first.
--   2. Heatmap / Horizontal Bar Chart of Toss-Win-Match-Win % across major venues.

CREATE OR REPLACE VIEW vw_toss_base AS
SELECT
    m.Match_Id,
    m.Venue_Id,
    m.Toss_Winner,
    m.Match_Winner,
    m.Toss_Decide,
    CASE WHEN m.Toss_Winner = m.Match_Winner THEN 1 ELSE 0 END AS toss_win_match,
    CASE WHEN m.Toss_Decide = 1 THEN 1 ELSE 0 END AS chose_field,
    CASE WHEN m.Toss_Decide = 2 THEN 1 ELSE 0 END AS chose_bat,
    CASE WHEN m.Toss_Decide = 1 AND m.Toss_Winner = m.Match_Winner THEN 1 ELSE 0 END AS field_and_win,
    CASE WHEN m.Toss_Decide = 2 AND m.Toss_Winner = m.Match_Winner THEN 1 ELSE 0 END AS bat_and_win
FROM Matches m
WHERE m.Match_Winner IS NOT NULL;

-- Overall Toss Decision Impact
SELECT
    COUNT(*) AS total_decided_matches,
    ROUND(100.0 * SUM(toss_win_match) / COUNT(*), 2) AS toss_winner_win_pct,
    ROUND(100.0 * SUM(chose_field) / COUNT(*), 2) AS chose_field_pct,
    ROUND(100.0 * SUM(chose_bat) / COUNT(*), 2) AS chose_bat_pct,
    ROUND(100.0 * SUM(field_and_win) / NULLIF(SUM(chose_field), 0), 2) AS field_first_win_pct,
    ROUND(100.0 * SUM(bat_and_win) / NULLIF(SUM(chose_bat), 0), 2) AS bat_first_win_pct
FROM vw_toss_base;

-- Venue-Level Toss Impact (Venues with >= 10 matches)
SELECT
    v.Venue_Id,
    v.Venue_Name,
    COUNT(*) AS matches_played,
    ROUND(100.0 * SUM(tb.toss_win_match) / COUNT(*), 2) AS toss_winner_win_pct,
    ROUND(100.0 * SUM(tb.field_and_win) / NULLIF(SUM(tb.chose_field), 0), 2) AS field_first_win_pct,
    ROUND(100.0 * SUM(tb.bat_and_win) / NULLIF(SUM(tb.chose_bat), 0), 2) AS bat_first_win_pct
FROM vw_toss_base tb
JOIN Venue v ON tb.Venue_Id = v.Venue_Id
GROUP BY v.Venue_Id, v.Venue_Name
HAVING COUNT(*) >= 10
ORDER BY toss_winner_win_pct DESC, v.Venue_Name;


-- S2.
-- Suggest some of the players who would be best fit for the team.

-- Top Batsmen Shortlist (Min 300 runs, Batting Avg > 30, ordered by Strike Rate)
WITH bat_stats AS (
    SELECT 
        bb.Striker AS Player_Id,
        SUM(COALESCE(bb.Runs_Scored, 0)) AS total_runs,
        SUM(CASE WHEN et.Extra_Name IS NULL OR LOWER(et.Extra_Name) <> 'wides' THEN 1 ELSE 0 END) AS balls_faced
    FROM Ball_by_Ball bb
    LEFT JOIN Extra_Runs er 
        ON bb.Match_Id = er.Match_Id
       AND bb.Innings_No = er.Innings_No
       AND bb.Over_Id = er.Over_Id
       AND bb.Ball_Id = er.Ball_Id
    LEFT JOIN Extra_Type et ON er.Extra_Type_Id = et.Extra_Id
    GROUP BY bb.Striker
),
out_stats AS (
    SELECT Player_Out AS Player_Id, COUNT(*) AS outs
    FROM Wicket_Taken wt
    JOIN Out_Type ot ON wt.Kind_Out = ot.Out_Id
    WHERE LOWER(ot.Out_Name) <> 'retired hurt'
    GROUP BY Player_Out
)
SELECT 
    p.Player_Id,
    p.Player_Name,
    bs.total_runs,
    ROUND(100.0 * bs.total_runs / bs.balls_faced, 2) AS strike_rate,
    ROUND(1.0 * bs.total_runs / COALESCE(NULLIF(os.outs, 0), 1), 2) AS batting_average
FROM bat_stats bs
JOIN Player p ON bs.Player_Id = p.Player_Id
LEFT JOIN out_stats os ON bs.Player_Id = os.Player_Id
WHERE bs.total_runs >= 300
  AND (1.0 * bs.total_runs / COALESCE(NULLIF(os.outs, 0), 1)) >= 30
ORDER BY strike_rate DESC, batting_average DESC;

-- Top Bowlers Shortlist (Min 120 legal balls, >= 20 bowler-credited wickets, ordered by Economy & Avg)
WITH bowl_balls AS (
    SELECT 
        bb.Bowler AS Player_Id,
        SUM(CASE WHEN et.Extra_Name IS NULL OR LOWER(et.Extra_Name) NOT IN ('wides', 'noballs') THEN 1 ELSE 0 END) AS legal_balls,
        SUM(COALESCE(bb.Runs_Scored, 0) + COALESCE(er.Extra_Runs, 0)) AS runs_conceded
    FROM Ball_by_Ball bb
    LEFT JOIN Extra_Runs er 
        ON bb.Match_Id = er.Match_Id
       AND bb.Innings_No = er.Innings_No
       AND bb.Over_Id = er.Over_Id
       AND bb.Ball_Id = er.Ball_Id
    LEFT JOIN Extra_Type et ON er.Extra_Type_Id = et.Extra_Id
    GROUP BY bb.Bowler
),
bowl_wickets AS (
    SELECT 
        bb.Bowler AS Player_Id,
        COUNT(*) AS wickets
    FROM Wicket_Taken wt
    JOIN Out_Type ot ON wt.Kind_Out = ot.Out_Id
    JOIN Ball_by_Ball bb 
        ON bb.Match_Id = wt.Match_Id
       AND bb.Innings_No = wt.Innings_No
       AND bb.Over_Id = wt.Over_Id
       AND bb.Ball_Id = wt.Ball_Id
    WHERE LOWER(ot.Out_Name) IN (
        'caught', 'bowled', 'lbw', 'stumped', 'caught and bowled', 'hit wicket'
    )
    GROUP BY bb.Bowler
)
SELECT 
    p.Player_Id,
    p.Player_Name,
    bw.wickets,
    ROUND(6.0 * bb.runs_conceded / bb.legal_balls, 2) AS economy_rate,
    ROUND(1.0 * bb.runs_conceded / bw.wickets, 2) AS bowling_average
FROM bowl_balls bb
JOIN bowl_wickets bw ON bb.Player_Id = bw.Player_Id
JOIN Player p ON bb.Player_Id = p.Player_Id
WHERE bb.legal_balls >= 120
  AND bw.wickets >= 20
ORDER BY economy_rate ASC, bowling_average ASC;


-- S3.
-- What are some of the parameters that should be focused on while selecting
-- the players?
-- Key Selection Parameters for RCB Auction Strategy:
--   1. Batting Strike Rate & Boundary % (crucial for high-scoring venues like M Chinnaswamy Stadium).
--   2. Batting Average & Multi-Season Consistency (reducing top-order collapse risk).
--   3. Bowling Economy Rate (especially in Powerplay overs 1-6 and Death overs 16-20).
--   4. Bowling Strike Rate & Wicket-Taking Ability (middle-over breakthroughs).
--   5. All-Round Versatility (players contributing with both bat and ball for squad balance).
--   6. Venue & Condition Adaptability (strong performance at M Chinnaswamy Stadium and away spin/pace tracks).
--   7. Experience & Availability (matches played, fitness/age profile, and domestic vs. overseas slot balance).

SELECT 
    p.Player_Id,
    p.Player_Name,
    c.Country_Name,
    bs_bat.Batting_hand,
    bs_bowl.Bowling_skill,
    COUNT(DISTINCT pm.Match_Id) AS total_matches_played,
    SUM(CASE WHEN m.Man_of_the_Match = p.Player_Id THEN 1 ELSE 0 END) AS mom_awards
FROM Player p
JOIN Country c ON p.Country_Name = c.Country_Id
JOIN Batting_Style bs_bat ON p.Batting_hand = bs_bat.Batting_Id
LEFT JOIN Bowling_Style bs_bowl ON p.Bowling_skill = bs_bowl.Bowling_Id
LEFT JOIN Player_Match pm ON p.Player_Id = pm.Player_Id
LEFT JOIN Matches m ON pm.Match_Id = m.Match_Id
GROUP BY p.Player_Id, p.Player_Name, c.Country_Name, bs_bat.Batting_hand, bs_bowl.Bowling_skill
HAVING COUNT(DISTINCT pm.Match_Id) >= 20
ORDER BY mom_awards DESC, total_matches_played DESC;


-- S4.
-- Which players offer versatility in their skills and can contribute
-- effectively with both bat and ball? (can you visualize the data for the
-- same)
-- Visualization: Quadrant Scatter Plot (X-axis: Batting Strike Rate or Avg, Y-axis: Bowling Economy or Wickets,
-- Bubble Size: Total Matches Played) to highlight true two-way all-rounders.

CREATE OR REPLACE VIEW top_batsmen AS
WITH bat_stats AS (
    SELECT 
        bb.Striker AS Player_Id,
        SUM(COALESCE(bb.Runs_Scored, 0)) AS total_runs,
        SUM(CASE WHEN et.Extra_Name IS NULL OR LOWER(et.Extra_Name) <> 'wides' THEN 1 ELSE 0 END) AS balls_faced
    FROM Ball_by_Ball bb
    LEFT JOIN Extra_Runs er 
        ON bb.Match_Id = er.Match_Id
       AND bb.Innings_No = er.Innings_No
       AND bb.Over_Id = er.Over_Id
       AND bb.Ball_Id = er.Ball_Id
    LEFT JOIN Extra_Type et ON er.Extra_Type_Id = et.Extra_Id
    GROUP BY bb.Striker
),
out_stats AS (
    SELECT Player_Out AS Player_Id, COUNT(*) AS outs
    FROM Wicket_Taken wt
    JOIN Out_Type ot ON wt.Kind_Out = ot.Out_Id
    WHERE LOWER(ot.Out_Name) <> 'retired hurt'
    GROUP BY Player_Out
)
SELECT 
    p.Player_Id,
    p.Player_Name,
    bs.total_runs,
    ROUND(100.0 * bs.total_runs / bs.balls_faced, 2) AS strike_rate,
    ROUND(1.0 * bs.total_runs / COALESCE(NULLIF(os.outs, 0), 1), 2) AS batting_average
FROM bat_stats bs
JOIN Player p ON bs.Player_Id = p.Player_Id
LEFT JOIN out_stats os ON bs.Player_Id = os.Player_Id
WHERE bs.total_runs >= 200
  AND (1.0 * bs.total_runs / COALESCE(NULLIF(os.outs, 0), 1)) >= 20;

CREATE OR REPLACE VIEW top_bowlers AS
WITH bowl_balls AS (
    SELECT 
        bb.Bowler AS Player_Id,
        SUM(CASE WHEN et.Extra_Name IS NULL OR LOWER(et.Extra_Name) NOT IN ('wides', 'noballs') THEN 1 ELSE 0 END) AS legal_balls,
        SUM(COALESCE(bb.Runs_Scored, 0) + COALESCE(er.Extra_Runs, 0)) AS runs_conceded
    FROM Ball_by_Ball bb
    LEFT JOIN Extra_Runs er 
        ON bb.Match_Id = er.Match_Id
       AND bb.Innings_No = er.Innings_No
       AND bb.Over_Id = er.Over_Id
       AND bb.Ball_Id = er.Ball_Id
    LEFT JOIN Extra_Type et ON er.Extra_Type_Id = et.Extra_Id
    GROUP BY bb.Bowler
),
bowl_wickets AS (
    SELECT 
        bb.Bowler AS Player_Id,
        COUNT(*) AS wickets
    FROM Wicket_Taken wt
    JOIN Out_Type ot ON wt.Kind_Out = ot.Out_Id
    JOIN Ball_by_Ball bb 
        ON bb.Match_Id = wt.Match_Id
       AND bb.Innings_No = wt.Innings_No
       AND bb.Over_Id = wt.Over_Id
       AND bb.Ball_Id = wt.Ball_Id
    WHERE LOWER(ot.Out_Name) IN (
        'caught', 'bowled', 'lbw', 'stumped', 'caught and bowled', 'hit wicket'
    )
    GROUP BY bb.Bowler
)
SELECT 
    p.Player_Id,
    p.Player_Name,
    bw.wickets,
    ROUND(6.0 * bb.runs_conceded / bb.legal_balls, 2) AS economy_rate,
    ROUND(1.0 * bb.runs_conceded / bw.wickets, 2) AS bowling_average
FROM bowl_balls bb
JOIN bowl_wickets bw ON bb.Player_Id = bw.Player_Id
JOIN Player p ON bb.Player_Id = p.Player_Id
WHERE bb.legal_balls >= 120
  AND bw.wickets >= 10;

SELECT 
    bm.Player_Id,
    bm.Player_Name,
    bm.total_runs,
    bm.strike_rate,
    bm.batting_average,
    bw.wickets,
    bw.economy_rate,
    bw.bowling_average
FROM top_batsmen bm
JOIN top_bowlers bw ON bm.Player_Id = bw.Player_Id
ORDER BY bm.strike_rate DESC, bw.economy_rate ASC;


-- S5.
-- Are there players whose presence positively influences the morale and
-- performance of the team? (justify your answer using visualization)
-- Visualization: Dumbbell / Grouped Bar Chart comparing Team Win % WITH the player
-- vs. Team Win % WITHOUT the player, alongside Man-of-the-Match award counts.

-- Part A: Top Man-of-the-Match Winners
SELECT 
    p.Player_Id,
    p.Player_Name,
    COUNT(*) AS mom_count
FROM Matches m
JOIN Player p ON m.Man_of_the_Match = p.Player_Id
GROUP BY p.Player_Id, p.Player_Name
HAVING COUNT(*) >= 4
ORDER BY mom_count DESC;

-- Part B: Team Win % With Player vs. Without Player (Min 25 appearances for a team)
WITH team_total_matches AS (
    SELECT 
        t.Team_Id,
        t.Team_Name,
        COUNT(*) AS team_matches,
        SUM(CASE WHEN m.Match_Winner = t.Team_Id THEN 1 ELSE 0 END) AS team_wins
    FROM Team t
    JOIN Matches m ON t.Team_Id = m.Team_1 OR t.Team_Id = m.Team_2
    WHERE m.Match_Winner IS NOT NULL
    GROUP BY t.Team_Id, t.Team_Name
),
player_team_stats AS (
    SELECT 
        pm.Player_Id,
        p.Player_Name,
        pm.Team_Id,
        COUNT(*) AS matches_with_player,
        SUM(CASE WHEN m.Match_Winner = pm.Team_Id THEN 1 ELSE 0 END) AS wins_with_player
    FROM Player_Match pm
    JOIN Matches m ON pm.Match_Id = m.Match_Id
    JOIN Player p ON pm.Player_Id = p.Player_Id
    WHERE m.Match_Winner IS NOT NULL
    GROUP BY pm.Player_Id, p.Player_Name, pm.Team_Id
)
SELECT 
    pts.Player_Name,
    ttm.Team_Name,
    pts.matches_with_player,
    ROUND(100.0 * pts.wins_with_player / pts.matches_with_player, 2) AS win_pct_with_player,
    (ttm.team_matches - pts.matches_with_player) AS matches_without_player,
    ROUND(
        100.0 * (ttm.team_wins - pts.wins_with_player) /
        NULLIF((ttm.team_matches - pts.matches_with_player), 0),
        2
    ) AS win_pct_without_player
FROM player_team_stats pts
JOIN team_total_matches ttm ON pts.Team_Id = ttm.Team_Id
WHERE pts.matches_with_player >= 25
ORDER BY win_pct_with_player DESC;


-- S6.
-- What would you suggest to RCB before going to the mega auction?
-- Strategic Recommendations for RCB Ahead of the Mega Auction:
--   1. Retain Core Match-Winners: Retain proven high-impact batters (e.g., V Kohli, AB de Villiers)
--      and primary strike bowlers (e.g., YS Chahal) who anchor RCB's win rate.
--   2. Target Death-Over Bowlers: RCB's bowling economy spikes in overs 16-20 at M Chinnaswamy Stadium.
--      Prioritize specialist yorker/death bowlers with economy < 8.5.
--   3. Strengthen Middle-Order Depth: Reduce over-reliance on the top 3 batters by acquiring
--      finishers and batting all-rounders capable of maintaining high strike rates in overs 11-20.
--   4. Acquire Chinnaswamy-Suited Wrist/Finger Spinners: Attacking spinners who take middle-over
--      wickets neutralize small boundaries.
--   5. Balance Domestic vs. Overseas Slots: Invest in capped/uncapped Indian middle-order batters
--      and seamers so overseas slots can be used flexibly for high-impact pace all-rounders.

-- Supporting Query: RCB Phase-Wise Run Rate & Wicket Differential (Batting vs. Bowling)
SELECT 
    CASE 
        WHEN bb.Over_Id BETWEEN 1 AND 6 THEN '1. Powerplay (1-6)'
        WHEN bb.Over_Id BETWEEN 7 AND 15 THEN '2. Middle Overs (7-15)'
        ELSE '3. Death Overs (16-20)'
    END AS match_phase,
    ROUND(
        6.0 * SUM(CASE WHEN t_bat.Team_Name = 'Royal Challengers Bangalore' THEN COALESCE(bb.Runs_Scored, 0) + COALESCE(er.Extra_Runs, 0) ELSE 0 END) /
        NULLIF(SUM(CASE WHEN t_bat.Team_Name = 'Royal Challengers Bangalore' AND (et.Extra_Name IS NULL OR LOWER(et.Extra_Name) NOT IN ('wides', 'noballs')) THEN 1 ELSE 0 END), 0),
        2
    ) AS rcb_batting_rr,
    ROUND(
        6.0 * SUM(CASE WHEN t_bowl.Team_Name = 'Royal Challengers Bangalore' THEN COALESCE(bb.Runs_Scored, 0) + COALESCE(er.Extra_Runs, 0) ELSE 0 END) /
        NULLIF(SUM(CASE WHEN t_bowl.Team_Name = 'Royal Challengers Bangalore' AND (et.Extra_Name IS NULL OR LOWER(et.Extra_Name) NOT IN ('wides', 'noballs')) THEN 1 ELSE 0 END), 0),
        2
    ) AS rcb_bowling_economy
FROM Ball_by_Ball bb
JOIN Team t_bat ON bb.Team_Batting = t_bat.Team_Id
JOIN Team t_bowl ON bb.Team_Bowling = t_bowl.Team_Id
LEFT JOIN Extra_Runs er 
    ON bb.Match_Id = er.Match_Id
   AND bb.Innings_No = er.Innings_No
   AND bb.Over_Id = er.Over_Id
   AND bb.Ball_Id = er.Ball_Id
LEFT JOIN Extra_Type et ON er.Extra_Type_Id = et.Extra_Id
WHERE t_bat.Team_Name = 'Royal Challengers Bangalore'
   OR t_bowl.Team_Name = 'Royal Challengers Bangalore'
GROUP BY match_phase
ORDER BY match_phase;


-- S7.
-- What do you think could be the factors contributing to the high-scoring
-- matches and the impact on viewership and team strategies
-- Analytical Insights:
--   - Key Contributors: High boundary percentages (4s and 6s), aggressive Powerplay scoring (overs 1-6),
--     death-over acceleration (overs 16-20), and flat pitches/short boundaries at venues like M Chinnaswamy Stadium.
--   - Viewership & Strategy Impact: While TV/streaming viewership metrics are not stored in this database,
--     high-scoring matches historically drive higher fan engagement and force teams to prioritize power-hitters,
--     bowling depth (6+ bowling options), and chasing after winning the toss.

-- Team-Wise Powerplay, Death-Over Runs & Boundary %
SELECT
    t.Team_Name,
    SUM(CASE WHEN bb.Over_Id BETWEEN 1 AND 6 THEN COALESCE(bb.Runs_Scored, 0) + COALESCE(er.Extra_Runs, 0) ELSE 0 END)
    AS powerplay_runs,
    SUM(CASE WHEN bb.Over_Id BETWEEN 16 AND 20 THEN COALESCE(bb.Runs_Scored, 0) + COALESCE(er.Extra_Runs, 0) ELSE 0 END)
    AS death_over_runs,
    ROUND(
        100.0 * SUM(CASE WHEN bb.Runs_Scored IN (4, 6) THEN bb.Runs_Scored ELSE 0 END) /
        SUM(COALESCE(bb.Runs_Scored, 0) + COALESCE(er.Extra_Runs, 0)),
        2
    ) AS boundary_run_pct
FROM Ball_by_Ball bb
LEFT JOIN Extra_Runs er 
    ON bb.Match_Id = er.Match_Id
   AND bb.Innings_No = er.Innings_No
   AND bb.Over_Id = er.Over_Id
   AND bb.Ball_Id = er.Ball_Id
JOIN Team t ON bb.Team_Batting = t.Team_Id
GROUP BY t.Team_Name
ORDER BY boundary_run_pct DESC, death_over_runs DESC;

-- High-Scoring Venues (Average Total Match Runs)
WITH match_totals AS (
    SELECT 
        bb.Match_Id,
        SUM(COALESCE(bb.Runs_Scored, 0) + COALESCE(er.Extra_Runs, 0)) AS total_match_runs
    FROM Ball_by_Ball bb
    LEFT JOIN Extra_Runs er 
        ON bb.Match_Id = er.Match_Id
       AND bb.Innings_No = er.Innings_No
       AND bb.Over_Id = er.Over_Id
       AND bb.Ball_Id = er.Ball_Id
    GROUP BY bb.Match_Id
)
SELECT 
    v.Venue_Name,
    COUNT(m.Match_Id) AS matches_played,
    ROUND(AVG(mt.total_match_runs), 2) AS avg_runs_per_match
FROM Venue v
JOIN Matches m ON v.Venue_Id = m.Venue_Id
JOIN match_totals mt ON m.Match_Id = mt.Match_Id
GROUP BY v.Venue_Name
HAVING COUNT(m.Match_Id) >= 5
ORDER BY avg_runs_per_match DESC;


-- S8.
-- Analyze the impact of home-ground advantage on team performance and
-- identify strategies to maximize this advantage for RCB.

-- Part A: RCB Home (M Chinnaswamy Stadium) vs. Away Record
WITH rcb AS (
    SELECT Team_Id FROM Team WHERE Team_Name = 'Royal Challengers Bangalore'
)
SELECT
    CASE WHEN v.Venue_Name = 'M Chinnaswamy Stadium' THEN 'Home (Chinnaswamy)' ELSE 'Away' END AS match_location,
    COUNT(*) AS total_matches,
    SUM(CASE WHEN m.Match_Winner = (SELECT Team_Id FROM rcb) THEN 1 ELSE 0 END) AS wins,
    SUM(CASE WHEN m.Match_Winner IS NOT NULL AND m.Match_Winner <> (SELECT Team_Id FROM rcb) THEN 1 ELSE 0 END) AS losses,
    ROUND(100.0 * SUM(CASE WHEN m.Match_Winner = (SELECT Team_Id FROM rcb) THEN 1 ELSE 0 END) / COUNT(*), 2) AS win_pct
FROM Matches m
JOIN Venue v ON m.Venue_Id = v.Venue_Id
WHERE m.Team_1 = (SELECT Team_Id FROM rcb)
   OR m.Team_2 = (SELECT Team_Id FROM rcb)
GROUP BY match_location;

-- Part B: RCB Bat First vs. Bowl First at M Chinnaswamy Stadium
WITH rcb AS (
    SELECT Team_Id FROM Team WHERE Team_Name = 'Royal Challengers Bangalore'
),
chinnaswamy_matches AS (
    SELECT
        m.Match_Id,
        CASE 
            WHEN (m.Toss_Winner = (SELECT Team_Id FROM rcb) AND m.Toss_Decide = 2)
              OR (m.Toss_Winner <> (SELECT Team_Id FROM rcb) AND m.Toss_Decide = 1)
            THEN 'Bat First'
            ELSE 'Bowl First'
        END AS rcb_innings_choice,
        m.Match_Winner
    FROM Matches m
    JOIN Venue v ON m.Venue_Id = v.Venue_Id
    WHERE v.Venue_Name = 'M Chinnaswamy Stadium'
      AND (m.Team_1 = (SELECT Team_Id FROM rcb) OR m.Team_2 = (SELECT Team_Id FROM rcb))
)
SELECT
    rcb_innings_choice,
    COUNT(*) AS matches_played,
    SUM(CASE WHEN Match_Winner = (SELECT Team_Id FROM rcb) THEN 1 ELSE 0 END) AS wins,
    SUM(CASE WHEN Match_Winner IS NOT NULL AND Match_Winner <> (SELECT Team_Id FROM rcb) THEN 1 ELSE 0 END) AS losses,
    ROUND(100.0 * SUM(CASE WHEN Match_Winner = (SELECT Team_Id FROM rcb) THEN 1 ELSE 0 END) / COUNT(*), 2) AS win_pct
FROM chinnaswamy_matches
GROUP BY rcb_innings_choice;


-- S9.
-- Come up with a visual and analytical analysis of the RCB's past season's
-- performance and potential reasons for them not winning a trophy.
-- Note: Matches table covers seasons 2013-2016 (Season_Id 6-9).
-- Visualization: Multi-series Combo Chart (Season Win % vs. Death-Over Economy & Middle-Order Run Share).

-- Season-Wise Win/Loss Trend for RCB
WITH rcb AS (
    SELECT Team_Id FROM Team WHERE Team_Name = 'Royal Challengers Bangalore'
)
SELECT 
    s.Season_Year,
    COUNT(*) AS matches_played,
    SUM(CASE WHEN m.Match_Winner = (SELECT Team_Id FROM rcb) THEN 1 ELSE 0 END) AS wins,
    SUM(CASE WHEN m.Match_Winner IS NOT NULL AND m.Match_Winner <> (SELECT Team_Id FROM rcb) THEN 1 ELSE 0 END) AS losses,
    ROUND(100.0 * SUM(CASE WHEN m.Match_Winner = (SELECT Team_Id FROM rcb) THEN 1 ELSE 0 END) / COUNT(*), 2) AS win_pct
FROM Matches m
JOIN Season s ON m.Season_Id = s.Season_Id
WHERE m.Team_1 = (SELECT Team_Id FROM rcb)
   OR m.Team_2 = (SELECT Team_Id FROM rcb)
GROUP BY s.Season_Year
ORDER BY s.Season_Year;

-- Playoff / Knockout Matches Involving RCB (Last 4 matches of each season)
CREATE OR REPLACE VIEW play_off_matches AS
WITH ranked_matches AS (
    SELECT
        m.Season_Id,
        s.Season_Year,
        m.Match_Id,
        m.Match_Date,
        v.Venue_Name,
        m.Team_1,
        m.Team_2,
        m.Match_Winner,
        m.Win_Margin,
        w.Win_Type,
        ROW_NUMBER() OVER (PARTITION BY m.Season_Id ORDER BY m.Match_Date DESC, m.Match_Id DESC) AS rnk
    FROM Matches m
    JOIN Season s ON m.Season_Id = s.Season_Id
    JOIN Venue v ON m.Venue_Id = v.Venue_Id
    JOIN Win_By w ON m.Win_Type = w.Win_Id
)
SELECT 
    Season_Year,Match_Id,
    Venue_Name,Team_1,Team_2,
    Match_Winner,Win_Margin,Win_Type,
    CASE 
        WHEN rnk = 1 THEN 'Final'
        WHEN rnk = 2 THEN 'Qualifier 2'
        WHEN rnk = 3 THEN 'Eliminator'
        WHEN rnk = 4 THEN 'Qualifier 1'
    END AS stage
FROM ranked_matches
WHERE rnk <= 4;

SELECT 
    pom.Season_Year,pom.stage,pom.Venue_Name,
    t1.Team_Name AS team_1,
    t2.Team_Name AS team_2,
    tw.Team_Name AS winner,
    pom.Win_Margin,pom.Win_Type
FROM play_off_matches pom
JOIN Team t1 ON pom.Team_1 = t1.Team_Id
JOIN Team t2 ON pom.Team_2 = t2.Team_Id
LEFT JOIN Team tw ON pom.Match_Winner = tw.Team_Id
WHERE t1.Team_Name = 'Royal Challengers Bangalore'
   OR t2.Team_Name = 'Royal Challengers Bangalore'
ORDER BY pom.Season_Year, pom.Match_Id;


-- S10.
-- How would you approach this problem, if the objective and subjective
-- questions weren't given?
-- Structured Analytical Framework (CRISP-DM / Data-Driven Auction Strategy):
--   1. Define Business Objective: Build a balanced, title-winning RCB squad optimized for M Chinnaswamy
--      Stadium (high-scoring home venue) and diverse away conditions within auction purse constraints.
--   2. Data Exploration & Schema Audit: Inspect all 20 tables, primary/foreign keys, season date ranges
--      (2013-2016 match coverage), null handling, and cricket-specific edge cases (wides/no-balls/run-outs).
--   3. Diagnostic Team Audit (RCB Gap Analysis): Benchmark RCB against league averages across phases
--      (Powerplay, Middle, Death), batting depth (top-3 dependency), home vs. away splits, and toss impact.
--   4. Player Valuation & Role Segmentation: Score players on normalized KPIs (Batting Avg, Strike Rate,
--      Boundary %, Bowling Economy, Bowling Strike Rate, Consistency/StdDev, and All-Round Index).
--   5. Auction Shortlisting & Recommendations: Rank target players by squad role (death bowlers, middle-order
--      finishers, wrist spinners, all-rounders) and build visual dashboards to guide bidding decisions.

-- Exploratory Diagnostic Query (Steps 2 & 3): Team Runs & Wickets per Match vs. League Benchmark (2013-2016)
WITH team_matches AS (
    SELECT 
        t.Team_Id,
        t.Team_Name,
        COUNT(DISTINCT m.Match_Id) AS matches_played,
        MIN(s.Season_Year) AS first_season,
        MAX(s.Season_Year) AS last_season
    FROM Team t
    JOIN Matches m ON t.Team_Id IN (m.Team_1, m.Team_2)
    JOIN Season s ON m.Season_Id = s.Season_Id
    GROUP BY t.Team_Id, t.Team_Name
),
team_batting AS (
    SELECT 
        bb.Team_Batting AS Team_Id,
        SUM(COALESCE(bb.Runs_Scored, 0) + COALESCE(er.Extra_Runs, 0)) AS total_runs
    FROM Ball_by_Ball bb
    LEFT JOIN Extra_Runs er 
        ON bb.Match_Id = er.Match_Id
       AND bb.Innings_No = er.Innings_No
       AND bb.Over_Id = er.Over_Id
       AND bb.Ball_Id = er.Ball_Id
    GROUP BY bb.Team_Batting
),
team_bowling AS (
    SELECT 
        bb.Team_Bowling AS Team_Id,
        COUNT(wt.Match_Id) AS total_wickets
    FROM Ball_by_Ball bb
    JOIN Wicket_Taken wt 
        ON bb.Match_Id = wt.Match_Id
       AND bb.Innings_No = wt.Innings_No
       AND bb.Over_Id = wt.Over_Id
       AND bb.Ball_Id = wt.Ball_Id
    GROUP BY bb.Team_Bowling
),
team_summary AS (
    SELECT 
        tm.Team_Name,
        CONCAT(tm.first_season, '-', tm.last_season) AS season_span,
        tm.matches_played,
        ROUND(1.0 * tb.total_runs / tm.matches_played, 2) AS avg_runs_per_match,
        ROUND(1.0 * tw.total_wickets / tm.matches_played, 2) AS avg_wkts_per_match
    FROM team_matches tm
    JOIN team_batting tb ON tm.Team_Id = tb.Team_Id
    JOIN team_bowling tw ON tm.Team_Id = tw.Team_Id
)
SELECT 
    Team_Name,
    season_span,
    matches_played,
    avg_runs_per_match,
    ROUND(avg_runs_per_match - AVG(avg_runs_per_match) OVER (), 2) AS runs_vs_league_avg,
    avg_wkts_per_match,
    ROUND(avg_wkts_per_match - AVG(avg_wkts_per_match) OVER (), 2) AS wkts_vs_league_avg
FROM team_summary
ORDER BY avg_runs_per_match DESC;

-- (Steps 4 & 5): Role-Based Player Valuation & Shortlisting Query
WITH legal_batting AS (
    SELECT
        bb.Striker AS Player_Id,
        SUM(COALESCE(bb.Runs_Scored, 0)) AS bat_runs,
        COUNT(*) AS legal_balls_faced,
        SUM(CASE WHEN bb.Runs_Scored IN (4, 6) THEN 1 ELSE 0 END) AS boundary_balls
    FROM Ball_by_Ball bb
    LEFT JOIN Extra_Runs er
        ON bb.Match_Id = er.Match_Id
       AND bb.Innings_No = er.Innings_No
       AND bb.Over_Id = er.Over_Id
       AND bb.Ball_Id = er.Ball_Id
    LEFT JOIN Extra_Type et
        ON er.Extra_Type_Id = et.Extra_Id
    WHERE et.Extra_Name IS NULL
       OR REPLACE(LOWER(et.Extra_Name), ' ', '') NOT IN ('wides', 'noballs')
    GROUP BY bb.Striker
),
dismissals AS (
    SELECT
        wt.Player_Out AS Player_Id,
        COUNT(*) AS times_out
    FROM Wicket_Taken wt
    GROUP BY wt.Player_Out
),
death_batting AS (
    SELECT
        bb.Striker AS Player_Id,
        SUM(COALESCE(bb.Runs_Scored, 0)) AS death_runs,
        COUNT(*) AS death_balls
    FROM Ball_by_Ball bb
    LEFT JOIN Extra_Runs er
        ON bb.Match_Id = er.Match_Id
       AND bb.Innings_No = er.Innings_No
       AND bb.Over_Id = er.Over_Id
       AND bb.Ball_Id = er.Ball_Id
    LEFT JOIN Extra_Type et
        ON er.Extra_Type_Id = et.Extra_Id
    WHERE bb.Over_Id BETWEEN 16 AND 20
      AND (et.Extra_Name IS NULL OR REPLACE(LOWER(et.Extra_Name), ' ', '') NOT IN ('wides', 'noballs'))
    GROUP BY bb.Striker
),
legal_bowling AS (
    SELECT
        bb.Bowler AS Player_Id,
        SUM(COALESCE(bb.Runs_Scored, 0) + COALESCE(er.Extra_Runs, 0)) AS runs_conceded,
        COUNT(*) AS legal_balls_bowled
    FROM Ball_by_Ball bb
    LEFT JOIN Extra_Runs er
        ON bb.Match_Id = er.Match_Id
       AND bb.Innings_No = er.Innings_No
       AND bb.Over_Id = er.Over_Id
       AND bb.Ball_Id = er.Ball_Id
    LEFT JOIN Extra_Type et
        ON er.Extra_Type_Id = et.Extra_Id
    WHERE et.Extra_Name IS NULL
       OR REPLACE(LOWER(et.Extra_Name), ' ', '') NOT IN ('wides', 'noballs')
    GROUP BY bb.Bowler
),
bowler_wickets AS (
    SELECT
        bb.Bowler AS Player_Id,
        COUNT(*) AS wickets_taken
    FROM Wicket_Taken wt
    JOIN Ball_by_Ball bb
        ON wt.Match_Id = bb.Match_Id
       AND wt.Innings_No = bb.Innings_No
       AND wt.Over_Id = bb.Over_Id
       AND wt.Ball_Id = bb.Ball_Id
    JOIN Out_Type ot
        ON wt.Kind_Out = ot.Out_Id
    WHERE LOWER(ot.Out_Name) NOT IN ('run out', 'retired hurt', 'obstructing the field')
    GROUP BY bb.Bowler
),
death_bowling AS (
    SELECT
        bb.Bowler AS Player_Id,
        SUM(COALESCE(bb.Runs_Scored, 0) + COALESCE(er.Extra_Runs, 0)) AS death_runs_conceded,
        COUNT(*) AS death_balls_bowled
    FROM Ball_by_Ball bb
    LEFT JOIN Extra_Runs er
        ON bb.Match_Id = er.Match_Id
       AND bb.Innings_No = er.Innings_No
       AND bb.Over_Id = er.Over_Id
       AND bb.Ball_Id = er.Ball_Id
    LEFT JOIN Extra_Type et
        ON er.Extra_Type_Id = et.Extra_Id
    WHERE bb.Over_Id BETWEEN 16 AND 20
      AND (et.Extra_Name IS NULL OR REPLACE(LOWER(et.Extra_Name), ' ', '') NOT IN ('wides', 'noballs'))
    GROUP BY bb.Bowler
),
player_metrics AS (
    SELECT
        p.Player_Id,
        p.Player_Name,
        COALESCE(bs.Bowling_skill, 'Unknown') AS bowling_style,
        COALESCE(lb.bat_runs, 0) AS bat_runs,
        ROUND(100.0 * lb.bat_runs / NULLIF(lb.legal_balls_faced, 0), 2) AS bat_sr,
        ROUND(1.0 * lb.bat_runs / NULLIF(d.times_out, 0), 2) AS bat_avg,
        ROUND(100.0 * lb.boundary_balls / NULLIF(lb.legal_balls_faced, 0), 2) AS boundary_pct,
        ROUND(100.0 * db.death_runs / NULLIF(db.death_balls, 0), 2) AS death_bat_sr,
        COALESCE(bw.wickets_taken, 0) AS wickets_taken,
        ROUND(6.0 * lbo.runs_conceded / NULLIF(lbo.legal_balls_bowled, 0), 2) AS bowl_econ,
        ROUND(1.0 * lbo.legal_balls_bowled / NULLIF(bw.wickets_taken, 0), 2) AS bowl_sr,
        ROUND(6.0 * dbo.death_runs_conceded / NULLIF(dbo.death_balls_bowled, 0), 2) AS death_econ
    FROM Player p
    LEFT JOIN Bowling_Style bs ON p.Bowling_skill = bs.Bowling_Id
    LEFT JOIN legal_batting lb ON p.Player_Id = lb.Player_Id
    LEFT JOIN dismissals d ON p.Player_Id = d.Player_Id
    LEFT JOIN death_batting db ON p.Player_Id = db.Player_Id
    LEFT JOIN legal_bowling lbo ON p.Player_Id = lbo.Player_Id
    LEFT JOIN bowler_wickets bw ON p.Player_Id = bw.Player_Id
    LEFT JOIN death_bowling dbo ON p.Player_Id = dbo.Player_Id
),
role_candidates AS (
    SELECT
        Player_Name,
        bowling_style,
        '1. Death-Over Bowler' AS target_role,
        wickets_taken,
        bowl_econ,
        death_econ,
        bat_runs,
        bat_sr,
        ROUND((wickets_taken * 2.0) + ((10.5 - COALESCE(death_econ, 10.5)) * 10.0), 2) AS role_score
    FROM player_metrics
    WHERE wickets_taken >= 20 AND death_econ IS NOT NULL

    UNION ALL

    SELECT
        Player_Name,
        bowling_style,
        '2. Middle-Order Finisher' AS target_role,
        wickets_taken,
        bowl_econ,
        death_econ,
        bat_runs,
        bat_sr,
        ROUND((bat_sr * 0.6) + (COALESCE(death_bat_sr, bat_sr) * 0.4) + (boundary_pct * 0.8), 2) AS role_score
    FROM player_metrics
    WHERE bat_runs >= 300 AND bat_sr >= 135

    UNION ALL

    SELECT
        Player_Name,
        bowling_style,
        '3. Spin Wicket-Taker' AS target_role,
        wickets_taken,
        bowl_econ,
        death_econ,
        bat_runs,
        bat_sr,
        ROUND((wickets_taken * 2.2) + ((9.0 - COALESCE(bowl_econ, 9.0)) * 12.0), 2) AS role_score
    FROM player_metrics
    WHERE wickets_taken >= 15
      AND (LOWER(bowling_style) LIKE '%spin%'
           OR LOWER(bowling_style) LIKE '%break%'
           OR LOWER(bowling_style) LIKE '%orthodox%'
           OR LOWER(bowling_style) LIKE '%chinaman%')

    UNION ALL

    SELECT
        Player_Name,
        bowling_style,
        '4. Dual-Skill All-Rounder' AS target_role,
        wickets_taken,
        bowl_econ,
        death_econ,
        bat_runs,
        bat_sr,
        ROUND((bat_sr * 0.5) + (COALESCE(bat_avg, 0) * 1.5) + (wickets_taken * 2.0) + ((9.5 - COALESCE(bowl_econ, 9.5)) * 8.0), 2) AS role_score
    FROM player_metrics
    WHERE bat_runs >= 250 AND wickets_taken >= 15
),
ranked_shortlist AS (
    SELECT
        target_role,
        DENSE_RANK() OVER (PARTITION BY target_role ORDER BY role_score DESC) AS role_rank,
        Player_Name,
        bowling_style,
        role_score,
        bat_runs,
        bat_sr,
        wickets_taken,
        bowl_econ,
        death_econ
    FROM role_candidates
)
SELECT
    target_role,
    role_rank,
    Player_Name,
    bowling_style,
    role_score,
    bat_runs,
    bat_sr,
    wickets_taken,
    bowl_econ,
    death_econ
FROM ranked_shortlist
WHERE role_rank <= 5
ORDER BY target_role, role_rank, Player_Name;


-- S11.
-- In the "Match" table, some entries in the "Opponent_Team" column are
-- incorrectly spelled as "Delhi_Capitals" instead of "Delhi_Daredevils".
-- Write an SQL query to replace all occurrences of "Delhi_Capitals" with
-- "Delhi_Daredevils".
-- Schema Note: In this database, the table is named `Matches` (with integer foreign keys
-- `Team_1` and `Team_2` referencing `Team.Team_Id`), and team names reside in `Team.Team_Name`.
-- Below are both the exact query requested for a `Match` table with `Opponent_Team` (commented out
-- so it does not throw an unknown-column error) and the schema-safe `UPDATE` on `Team.Team_Name`.

/*
-- Literal query if your evaluation schema has Match.Opponent_Team:
UPDATE `Match`
SET Opponent_Team = 'Delhi_Daredevils'
WHERE Opponent_Team = 'Delhi_Capitals';
*/

-- Schema-compatible query for the provided `ipl` database (`Team` table):
UPDATE Team
SET Team_Name = 'Delhi Daredevils'
WHERE Team_Name IN ('Delhi_Capitals', 'Delhi Capitals');


/* ===================================== END OF FILE ===================================== */
