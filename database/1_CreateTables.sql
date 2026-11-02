USE FitLifeHub
GO

CREATE TABLE dbo.Branch (
    BranchID VARCHAR(20) NOT NULL,
    BranchName     NVARCHAR(100) NOT NULL,
    Address        NVARCHAR(255) NOT NULL,
    PhoneNumber    VARCHAR(15)  NULL,
    OpenTime       TIME(0)      NULL,
    CloseTime      TIME(0)      NULL,
    Status         VARCHAR(20)  NOT NULL,
    CONSTRAINT PK_Branch PRIMARY KEY (BranchID)
);

GO

CREATE TABLE dbo.ServicePackage (
    ServiceID       VARCHAR(20)   NOT NULL,
    ServiceName     NVARCHAR(100) NOT NULL,
    ServiceType     NVARCHAR(50)  NOT NULL,
    DurationMonth   INT           NULL,
    Price           DECIMAL(18,2) NOT NULL,
    Description     NVARCHAR(500) NULL,
    Status          VARCHAR(20)   NOT NULL,
    CONSTRAINT PK_ServicePackage PRIMARY KEY (ServiceID),
    CONSTRAINT CK_ServicePackage_Price CHECK (Price >= 0),
    CONSTRAINT CK_ServicePackage_Duration CHECK (
        DurationMonth IS NULL OR DurationMonth > 0
    )
);

GO

CREATE TABLE dbo.ProductPackage (
    ProductID       VARCHAR(20)   NOT NULL,
    ProductName     NVARCHAR(100) NOT NULL,
    ProductType     NVARCHAR(50)  NULL,
    Price           DECIMAL(18,2) NOT NULL,
    StockQuantity   INT           NOT NULL,
    Description     NVARCHAR(500) NULL,
    Status          VARCHAR(20)   NOT NULL,
    CONSTRAINT PK_ProductPackage PRIMARY KEY (ProductID),
    CONSTRAINT CK_ProductPackage_Price CHECK (Price >= 0),
    CONSTRAINT CK_ProductPackage_Stock CHECK (StockQuantity >= 0)
);

GO

CREATE TABLE dbo.Staff (
    StaffID       VARCHAR(20)   NOT NULL,
    FullName      NVARCHAR(100) NOT NULL,
    PhoneNumber   VARCHAR(15)  NULL,
    Email         VARCHAR(254) NULL,
    Address       NVARCHAR(255) NULL,
    Gender        NVARCHAR(20)  NULL,
    PersonalID    VARCHAR(20)   NOT NULL,
    DateOfBirth   DATE          NULL,
    HireDate      DATE          NOT NULL,
    Position      NVARCHAR(50)  NOT NULL,
    Salary        DECIMAL(18,2) NOT NULL,
    Status        VARCHAR(20)   NOT NULL,
    CONSTRAINT PK_Staff PRIMARY KEY (StaffID),
    CONSTRAINT UQ_Staff_PersonalID UNIQUE (PersonalID),
    CONSTRAINT CK_Staff_Salary CHECK (Salary >= 0)
);

GO

CREATE TABLE dbo.Tier (
     TierID          VARCHAR(20)   NOT NULL,
    TierName        NVARCHAR(50)  NOT NULL,
    MinimumPoints   INT           NOT NULL,
    DiscountRate    DECIMAL(5,2)  NOT NULL,
    Description     NVARCHAR(500) NULL,
    CONSTRAINT PK_Tier PRIMARY KEY (TierID),
    CONSTRAINT UQ_Tier_TierName UNIQUE (TierName),
    CONSTRAINT CK_Tier_MinimumPoints CHECK (MinimumPoints >= 0),
    CONSTRAINT CK_Tier_DiscountRate CHECK (
        DiscountRate >= 0 AND DiscountRate <= 100
    )
);

GO

CREATE TABLE dbo.Member (
    MemberID       VARCHAR(20)   NOT NULL,
    FullName       NVARCHAR(100) NOT NULL,
    PhoneNumber    VARCHAR(15)   NOT NULL,
    Email          VARCHAR(254)  NULL,
    Address        NVARCHAR(255) NULL,
    Gender         NVARCHAR(20)  NULL,
    PersonalID     VARCHAR(20)   NULL,
    DateOfBirth    DATE          NULL,
    RegisterDate   DATE          NOT NULL,
    BranchID       VARCHAR(20)   NOT NULL,
    Status         VARCHAR(20)   NOT NULL,
    CONSTRAINT PK_Member PRIMARY KEY (MemberID),
    CONSTRAINT UQ_Member_Phone UNIQUE (PhoneNumber),
    CONSTRAINT UQ_Member_Email UNIQUE (Email),
    CONSTRAINT UQ_Member_PersonalID UNIQUE (PersonalID),
    CONSTRAINT FK_Member_Branch FOREIGN KEY (BranchID)
        REFERENCES dbo.Branch(BranchID)
);

GO

CREATE TABLE dbo.EmployeeAssignment (
    AssignmentID      VARCHAR(20) NOT NULL,
    StaffID           VARCHAR(20) NOT NULL,
    BranchID          VARCHAR(20) NOT NULL,
    StartDate         DATE        NOT NULL,
    EndDate           DATE        NULL,
    AssignmentStatus  VARCHAR(20) NOT NULL,
    CONSTRAINT PK_EmployeeAssignment PRIMARY KEY (AssignmentID),
    CONSTRAINT FK_EmployeeAssignment_Staff FOREIGN KEY (StaffID)
        REFERENCES dbo.Staff(StaffID),
    CONSTRAINT FK_EmployeeAssignment_Branch FOREIGN KEY (BranchID)
        REFERENCES dbo.Branch(BranchID),
    CONSTRAINT CK_EmployeeAssignment_Dates CHECK (
        EndDate IS NULL OR EndDate >= StartDate
    )
);

GO

CREATE TABLE dbo.Trainer (
    StaffID           VARCHAR(20)   NOT NULL,
    Specialty         NVARCHAR(100) NULL,
    ExperienceYears   INT           NOT NULL,
    Certification     NVARCHAR(255) NULL,
    CONSTRAINT PK_Trainer PRIMARY KEY (StaffID),
    CONSTRAINT FK_Trainer_Staff FOREIGN KEY (StaffID)
        REFERENCES dbo.Staff(StaffID),
    CONSTRAINT CK_Trainer_Experience CHECK (ExperienceYears >= 0)
);

GO

CREATE TABLE dbo.BranchFacility (
     FacilityID     VARCHAR(20)   NOT NULL,
    BranchID       VARCHAR(20)   NOT NULL,
    FacilityName   NVARCHAR(100) NOT NULL,
    FacilityType   NVARCHAR(50)  NOT NULL,
    Capacity       INT           NULL,
    Status         VARCHAR(20)   NOT NULL,
    CONSTRAINT PK_BranchFacility PRIMARY KEY (FacilityID),
    CONSTRAINT FK_BranchFacility_Branch FOREIGN KEY (BranchID)
        REFERENCES dbo.Branch(BranchID),
    CONSTRAINT CK_BranchFacility_Capacity CHECK (
        Capacity IS NULL OR Capacity >= 0
    )
);

GO

CREATE TABLE dbo.Equipment (
    EquipmentID         VARCHAR(20)   NOT NULL,
    BranchID            VARCHAR(20)   NOT NULL,
    EquipmentName       NVARCHAR(100) NOT NULL,
    PurchaseDate        DATE          NULL,
    LastMaintenanceDate DATE          NULL,
    Status              VARCHAR(20)   NOT NULL,
    CONSTRAINT PK_Equipment PRIMARY KEY (EquipmentID),
    CONSTRAINT FK_Equipment_Branch FOREIGN KEY (BranchID)
        REFERENCES dbo.Branch(BranchID)
);

GO

CREATE TABLE dbo.MemberPackage (
    MemberPackageID   VARCHAR(20) NOT NULL,
    MemberID          VARCHAR(20) NOT NULL,
    ServiceID         VARCHAR(20) NOT NULL,
    StartDate         DATE        NOT NULL,
    EndDate           DATE        NOT NULL,
    RemainingSessions INT         NULL,
    Status            VARCHAR(20) NOT NULL,
    CONSTRAINT PK_MemberPackage PRIMARY KEY (MemberPackageID),
    CONSTRAINT FK_MemberPackage_Member FOREIGN KEY (MemberID)
        REFERENCES dbo.Member(MemberID),
    CONSTRAINT FK_MemberPackage_ServicePackage FOREIGN KEY (ServiceID)
        REFERENCES dbo.ServicePackage(ServiceID),
    CONSTRAINT CK_MemberPackage_Dates CHECK (EndDate >= StartDate),
    CONSTRAINT CK_MemberPackage_Sessions CHECK (
        RemainingSessions IS NULL OR RemainingSessions >= 0
    )
);

GO

CREATE TABLE dbo.MemberPoint (
    MemberID      VARCHAR(20)   NOT NULL,
    CurrentPoint  INT           NOT NULL,
    TotalSpent    DECIMAL(18,2) NOT NULL,
    TierID        VARCHAR(20)   NOT NULL,
    LastUpdated   DATETIME2(0)  NOT NULL,
    CONSTRAINT PK_MemberPoint PRIMARY KEY (MemberID),
    CONSTRAINT FK_MemberPoint_Member FOREIGN KEY (MemberID)
        REFERENCES dbo.Member(MemberID),
    CONSTRAINT FK_MemberPoint_Tier FOREIGN KEY (TierID)
        REFERENCES dbo.Tier(TierID),
    CONSTRAINT CK_MemberPoint_CurrentPoint CHECK (CurrentPoint >= 0),
    CONSTRAINT CK_MemberPoint_TotalSpent CHECK (TotalSpent >= 0)
);

GO

CREATE TABLE dbo.CheckIn (
    CheckInID      VARCHAR(20)  NOT NULL,
    MemberID       VARCHAR(20)  NOT NULL,
    BranchID       VARCHAR(20)  NOT NULL,
    TimeIn         DATETIME2(0) NOT NULL,
    TimeOut        DATETIME2(0) NULL,
    CheckInStatus  VARCHAR(20)  NOT NULL,
    CONSTRAINT PK_CheckIn PRIMARY KEY (CheckInID),
    CONSTRAINT FK_CheckIn_Member FOREIGN KEY (MemberID)
        REFERENCES dbo.Member(MemberID),
    CONSTRAINT FK_CheckIn_Branch FOREIGN KEY (BranchID)
        REFERENCES dbo.Branch(BranchID),
    CONSTRAINT CK_CheckIn_Times CHECK (
        TimeOut IS NULL OR TimeOut >= TimeIn
    )
);

GO

CREATE TABLE dbo.Appointment (
    AppointmentID   VARCHAR(20)   NOT NULL,
    MemberID        VARCHAR(20)   NOT NULL,
    TrainerID       VARCHAR(20)   NOT NULL,
    StartDateTime   DATETIME2(0)  NOT NULL,
    EndDateTime     DATETIME2(0)  NOT NULL,
    BookingDate     DATETIME2(0)  NOT NULL,
    Status          VARCHAR(20)   NOT NULL,
    Notes           NVARCHAR(500) NULL,
    CONSTRAINT PK_Appointment PRIMARY KEY (AppointmentID),
    CONSTRAINT FK_Appointment_Member FOREIGN KEY (MemberID)
        REFERENCES dbo.Member(MemberID),
    CONSTRAINT FK_Appointment_Trainer FOREIGN KEY (TrainerID)
        REFERENCES dbo.Trainer(StaffID),
    CONSTRAINT CK_Appointment_Times CHECK (
        EndDateTime > StartDateTime
    )
);

GO

CREATE TABLE dbo.AttendanceLog (
    LogID        VARCHAR(20)  NOT NULL,
    CheckInID    VARCHAR(20)  NOT NULL,
    ActionType   VARCHAR(30)  NOT NULL,
    ActionTime   DATETIME2(0) NOT NULL,
    CONSTRAINT PK_AttendanceLog PRIMARY KEY (LogID),
    CONSTRAINT FK_AttendanceLog_CheckIn FOREIGN KEY (CheckInID)
        REFERENCES dbo.CheckIn(CheckInID)
);

GO

CREATE TABLE dbo.TrainingSession (
     SessionID        VARCHAR(20)   NOT NULL,
    AppointmentID    VARCHAR(20)   NOT NULL,
    AssignmentID     VARCHAR(20)   NOT NULL,
    ActualStartTime  DATETIME2(0)  NULL,
    ActualEndTime    DATETIME2(0)  NULL,
    SessionStatus    VARCHAR(20)   NOT NULL,
    Notes            NVARCHAR(500) NULL,
    CONSTRAINT PK_TrainingSession PRIMARY KEY (SessionID),
    CONSTRAINT UQ_TrainingSession_Appointment UNIQUE (AppointmentID),
    CONSTRAINT FK_TrainingSession_Appointment FOREIGN KEY (AppointmentID)
        REFERENCES dbo.Appointment(AppointmentID),
    CONSTRAINT FK_TrainingSession_Assignment FOREIGN KEY (AssignmentID)
        REFERENCES dbo.EmployeeAssignment(AssignmentID),
    CONSTRAINT CK_TrainingSession_Times CHECK (
        ActualStartTime IS NULL
        OR ActualEndTime IS NULL
        OR ActualEndTime >= ActualStartTime
    )
);

GO

CREATE TABLE dbo.Invoice (
     InvoiceID       VARCHAR(20)   NOT NULL,
    MemberID        VARCHAR(20)   NOT NULL,
    InvoiceDate     DATETIME2(0)  NOT NULL,
    TotalAmount     DECIMAL(18,2) NOT NULL,
    DiscountAmount  DECIMAL(18,2) NOT NULL,
    FinalAmount     DECIMAL(18,2) NOT NULL,
    InvoiceStatus   VARCHAR(20)   NOT NULL,
    CONSTRAINT PK_Invoice PRIMARY KEY (InvoiceID),
    CONSTRAINT FK_Invoice_Member FOREIGN KEY (MemberID)
        REFERENCES dbo.Member(MemberID),
    CONSTRAINT CK_Invoice_Amounts CHECK (
        TotalAmount >= 0
        AND DiscountAmount >= 0
        AND FinalAmount >= 0
        AND DiscountAmount <= TotalAmount
    )
);

GO

CREATE TABLE dbo.InvoiceDetail (
    InvoiceDetailID  VARCHAR(20)   NOT NULL,
    InvoiceID        VARCHAR(20)   NOT NULL,
    ProductID        VARCHAR(20)   NULL,
    ServiceID        VARCHAR(20)   NULL,
    Quantity         INT           NOT NULL,
    UnitPrice        DECIMAL(18,2) NOT NULL,
    TotalPrice       DECIMAL(18,2) NOT NULL,
    CONSTRAINT PK_InvoiceDetail PRIMARY KEY (InvoiceDetailID),
    CONSTRAINT FK_InvoiceDetail_Invoice FOREIGN KEY (InvoiceID)
        REFERENCES dbo.Invoice(InvoiceID),
    CONSTRAINT FK_InvoiceDetail_Product FOREIGN KEY (ProductID)
        REFERENCES dbo.ProductPackage(ProductID),
    CONSTRAINT FK_InvoiceDetail_Service FOREIGN KEY (ServiceID)
        REFERENCES dbo.ServicePackage(ServiceID),
    CONSTRAINT CK_InvoiceDetail_OneItemType CHECK (
        (ProductID IS NOT NULL AND ServiceID IS NULL)
        OR
        (ProductID IS NULL AND ServiceID IS NOT NULL)
    ),
    CONSTRAINT CK_InvoiceDetail_Quantity CHECK (Quantity > 0),
    CONSTRAINT CK_InvoiceDetail_Prices CHECK (
        UnitPrice >= 0 AND TotalPrice >= 0
    )
);

GO

CREATE TABLE dbo.Payment (
    PaymentID      VARCHAR(20)   NOT NULL,
    InvoiceID      VARCHAR(20)   NOT NULL,
    PaymentDate    DATETIME2(0)  NOT NULL,
    AmountPaid     DECIMAL(18,2) NOT NULL,
    PaymentMethod  VARCHAR(30)   NOT NULL,
    PaymentStatus  VARCHAR(20)   NOT NULL,
    TransactionID  VARCHAR(100)  NULL,
    CONSTRAINT PK_Payment PRIMARY KEY (PaymentID),
    CONSTRAINT FK_Payment_Invoice FOREIGN KEY (InvoiceID)
        REFERENCES dbo.Invoice(InvoiceID),
    CONSTRAINT CK_Payment_Amount CHECK (AmountPaid >= 0)
);

GO

CREATE TABLE PointHistory (
    HistoryID       VARCHAR(20)   NOT NULL,
    MemberID        VARCHAR(20)   NOT NULL,
    InvoiceID       VARCHAR(20)   NULL,
    PointsEarned    INT           NOT NULL,
    PointsRedeemed  INT           NOT NULL,
    TransactionDate DATETIME2(0)  NOT NULL,
    Description     NVARCHAR(500) NULL,
    CONSTRAINT PK_PointHistory PRIMARY KEY (HistoryID),
    CONSTRAINT FK_PointHistory_Member FOREIGN KEY (MemberID)
        REFERENCES dbo.Member(MemberID),
    CONSTRAINT FK_PointHistory_Invoice FOREIGN KEY (InvoiceID)
        REFERENCES dbo.Invoice(InvoiceID),
    CONSTRAINT CK_PointHistory_Points CHECK (
        PointsEarned >= 0 AND PointsRedeemed >= 0
    )
);

GO 

CREATE TABLE dbo.MemberTierHistory (
    TierHistoryID  VARCHAR(20)  NOT NULL,
    MemberID       VARCHAR(20)  NOT NULL,
    TierID         VARCHAR(20)  NOT NULL,
    EffectiveFrom  DATETIME2(0) NOT NULL,
    EffectiveTo    DATETIME2(0) NULL,
    CONSTRAINT PK_MemberTierHistory PRIMARY KEY (TierHistoryID),
    CONSTRAINT FK_MemberTierHistory_Member FOREIGN KEY (MemberID)
        REFERENCES dbo.Member(MemberID),
    CONSTRAINT FK_MemberTierHistory_Tier FOREIGN KEY (TierID)
        REFERENCES dbo.Tier(TierID),
    CONSTRAINT CK_MemberTierHistory_Dates CHECK (
        EffectiveTo IS NULL OR EffectiveTo >= EffectiveFrom
    )
);