-- MySQL setup. Put the clean_data folder next to this file and run from that folder:
--   mysql --local-infile=1 -u root -p < rideshare_project.sql
DROP DATABASE IF EXISTS rideshare; CREATE DATABASE rideshare; USE rideshare;
CREATE TABLE users(UserID VARCHAR(10) PRIMARY KEY, Name VARCHAR(60), JoinDate DATE, City VARCHAR(30), ReferralUsed VARCHAR(3), TotalRides INT);
CREATE TABLE drivers(DriverID VARCHAR(10) PRIMARY KEY, Name VARCHAR(60), JoinDate DATE, City VARCHAR(30), VehicleType VARCHAR(20), TotalRides INT, AvgRating DECIMAL(3,2), IsActive TINYINT);
-- rides.UserID has no foreign key: 198 ride users are missing from the user master
CREATE TABLE rides(RideID VARCHAR(10) PRIMARY KEY, RideDate DATE, UserID VARCHAR(10), DriverID VARCHAR(10), Start_Location VARCHAR(30), End_Location VARCHAR(30), Distance_km DECIMAL(8,1), Duration_min INT, Fare DECIMAL(10,2), Tip DECIMAL(8,2), Rating DECIMAL(2,1), PaymentMethod VARCHAR(20), Status VARCHAR(15), FOREIGN KEY(DriverID) REFERENCES drivers(DriverID), INDEX(UserID));
CREATE TABLE payments(PaymentID VARCHAR(10) PRIMARY KEY, RideID VARCHAR(10), Amount DECIMAL(10,2), PaymentDate DATE, PaymentMethod VARCHAR(20), PromoApplied VARCHAR(3), Status VARCHAR(15), FOREIGN KEY(RideID) REFERENCES rides(RideID));
CREATE TABLE tickets(TicketID VARCHAR(10) PRIMARY KEY, UserID VARCHAR(10), RideID VARCHAR(10), IssueType VARCHAR(30), OpenDate DATE, CloseDate DATE, Status VARCHAR(15), FOREIGN KEY(RideID) REFERENCES rides(RideID));
LOAD DATA LOCAL INFILE 'clean_data/Users_clean.csv' INTO TABLE users FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '
' IGNORE 1 LINES;
LOAD DATA LOCAL INFILE 'clean_data/Drivers.csv' INTO TABLE drivers FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '
' IGNORE 1 LINES;
LOAD DATA LOCAL INFILE 'clean_data/Rides.csv' INTO TABLE rides FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '
' IGNORE 1 LINES;
LOAD DATA LOCAL INFILE 'clean_data/Payments.csv' INTO TABLE payments FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '
' IGNORE 1 LINES;
LOAD DATA LOCAL INFILE 'clean_data/SupportTickets.csv' INTO TABLE tickets FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '
' IGNORE 1 LINES;

-- Assumption: 'today' for SQL is the last ride date, 2025-07-31
-- Q1 Users who joined in 2024 and used a referral
SELECT UserID,Name,JoinDate,City FROM users WHERE YEAR(JoinDate)=2024 AND ReferralUsed='YES' ORDER BY JoinDate;
-- Q2 Completed Wallet rides over 30 km
SELECT * FROM rides WHERE Distance_km>30 AND PaymentMethod='Wallet' AND Status='Completed' ORDER BY Distance_km DESC;
-- Q3 Ride count per driver (all statuses)
SELECT d.DriverID,d.Name,COUNT(r.RideID) Rides FROM drivers d LEFT JOIN rides r USING(DriverID) GROUP BY d.DriverID,d.Name ORDER BY Rides DESC;
-- Q4 Drivers with no completed ride in the 60 days up to the data end date 2025-07-31
SELECT d.DriverID,d.Name,d.City,d.IsActive FROM drivers d WHERE NOT EXISTS (SELECT 1 FROM rides r WHERE r.DriverID=d.DriverID AND r.Status='Completed' AND r.RideDate > DATE_SUB('2025-07-31',INTERVAL 60 DAY));
-- Q5 Tickets not resolved
SELECT t.TicketID,u.Name UserName,r.RideDate,t.IssueType,t.Status FROM tickets t LEFT JOIN users u ON u.UserID=t.UserID LEFT JOIN rides r ON r.RideID=t.RideID WHERE t.Status<>'Resolved' ORDER BY t.TicketID;
-- Q6 Average fare per vehicle type (completed)
SELECT d.VehicleType,ROUND(AVG(r.Fare),2) AvgFare,COUNT(*) Rides FROM rides r JOIN drivers d USING(DriverID) WHERE r.Status='Completed' GROUP BY d.VehicleType ORDER BY AvgFare DESC;
-- Q7 Completed rides per payment method per start city
SELECT Start_Location City,PaymentMethod,COUNT(*) Rides FROM rides WHERE Status='Completed' GROUP BY 1,2 ORDER BY 1,3 DESC;
-- Q8 Average distance and duration per driver (completed)
SELECT DriverID,ROUND(AVG(Distance_km),2) AvgKm,ROUND(AVG(Duration_min),2) AvgMin FROM rides WHERE Status='Completed' GROUP BY DriverID ORDER BY DriverID;
-- Q9 Highest average tip-to-fare ratio
SELECT d.DriverID,d.Name,ROUND(AVG(r.Tip/r.Fare)*100,3) AvgTipPct,COUNT(*) Rides FROM rides r JOIN drivers d USING(DriverID) WHERE r.Status='Completed' GROUP BY d.DriverID,d.Name ORDER BY AvgTipPct DESC LIMIT 10;
-- Q10 Tickets per issue type per ride start city
SELECT r.Start_Location City,t.IssueType,COUNT(*) Tickets FROM tickets t JOIN rides r USING(RideID) GROUP BY 1,2 ORDER BY 1,3 DESC;
-- Q11 Rank drivers within home city by completed rides
SELECT d.City,d.DriverID,d.Name,COUNT(r.RideID) Completed,RANK() OVER(PARTITION BY d.City ORDER BY COUNT(r.RideID) DESC) CityRank FROM drivers d LEFT JOIN rides r ON r.DriverID=d.DriverID AND r.Status='Completed' GROUP BY d.City,d.DriverID,d.Name ORDER BY d.City,CityRank;
-- Q12 Cumulative revenue (fare+tip, completed) per user
SELECT UserID,RideDate,RideID,Fare+Tip Revenue,SUM(Fare+Tip) OVER(PARTITION BY UserID ORDER BY RideDate,RideID ROWS UNBOUNDED PRECEDING) CumulativeRevenue FROM rides WHERE Status='Completed' ORDER BY UserID,RideDate,RideID;
-- Q13 Last ride date per user
SELECT UserID,MAX(RideDate) LastRide FROM rides GROUP BY UserID ORDER BY UserID;
-- Q14 Running average fare per user
SELECT UserID,RideID,RideDate,Fare,ROUND(AVG(Fare) OVER(PARTITION BY UserID ORDER BY RideDate,RideID ROWS UNBOUNDED PRECEDING),2) RunningAvgFare FROM rides ORDER BY UserID,RideDate,RideID;
-- Q15 Users with tickets who never tipped
SELECT DISTINCT t.UserID FROM tickets t WHERE NOT EXISTS (SELECT 1 FROM rides r WHERE r.UserID=t.UserID AND r.Tip>0);
-- Q16 Drivers whose monthly average rating rose May < June < July 2025
WITH m AS (SELECT DriverID,MONTH(RideDate) mth,AVG(Rating) a FROM rides WHERE Status='Completed' AND RideDate>='2025-05-01' GROUP BY DriverID,MONTH(RideDate))
SELECT m5.DriverID,ROUND(m5.a,2) May,ROUND(m6.a,2) June,ROUND(m7.a,2) July FROM m m5 JOIN m m6 ON m6.DriverID=m5.DriverID AND m6.mth=6 JOIN m m7 ON m7.DriverID=m5.DriverID AND m7.mth=7 WHERE m5.mth=5 AND m6.a>m5.a AND m7.a>m6.a ORDER BY July DESC;
-- Q17 Top 3 start cities by revenue, using a subquery
SELECT City,Revenue FROM (SELECT Start_Location City,SUM(Fare+Tip) Revenue FROM rides WHERE Status='Completed' GROUP BY Start_Location) x ORDER BY Revenue DESC LIMIT 3;
-- Q18 Completed rides starting in the driver's home city
SELECT d.DriverID,d.Name,d.City,COUNT(r.RideID) HomeCityRides FROM drivers d LEFT JOIN rides r ON r.DriverID=d.DriverID AND r.Start_Location=d.City AND r.Status='Completed' GROUP BY d.DriverID,d.Name,d.City ORDER BY HomeCityRides DESC;
-- Q19 Most common vehicle type among drivers with more than 1000 rides
SELECT VehicleType,COUNT(*) Drivers FROM drivers WHERE TotalRides>1000 GROUP BY VehicleType ORDER BY Drivers DESC;
-- Q20 Users with more than 5 rides and no successful payment
SELECT r.UserID,COUNT(DISTINCT r.RideID) Rides FROM rides r LEFT JOIN payments p ON p.RideID=r.RideID AND p.Status='Success' GROUP BY r.UserID HAVING Rides>5 AND COUNT(p.PaymentID)=0;
-- Q21 Highest average fare per minute, completed rides over 10 km
SELECT d.DriverID,d.Name,ROUND(AVG(r.Fare/r.Duration_min),2) FarePerMin,COUNT(*) Rides FROM rides r JOIN drivers d USING(DriverID) WHERE r.Distance_km>10 AND r.Status='Completed' GROUP BY d.DriverID,d.Name ORDER BY FarePerMin DESC LIMIT 10;
