
USE DW_HOSPITAL;
GO

-- =============================================
-- CREAR DIMENSION DIM_HORA
-- =============================================

IF OBJECT_ID('dbo.DIM_HORA', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.DIM_HORA
    (
        SK_HORA       TINYINT      NOT NULL,
        HORA_NUM      TINYINT      NOT NULL,
        FRANJA        NVARCHAR(20) NOT NULL,
        ES_HORA_PICO  BIT          NOT NULL
            CONSTRAINT DF_DIM_HORA_PICO DEFAULT (0),

        CONSTRAINT PK_DIM_HORA
            PRIMARY KEY (SK_HORA),

        CONSTRAINT UQ_DIM_HORA_NUM
            UNIQUE (HORA_NUM),

        CONSTRAINT CK_DIM_HORA_RANGO
            CHECK (SK_HORA BETWEEN 0 AND 23)
    );
END;
GO

-- =============================================
-- INSERTAR LAS 24 HORAS
-- =============================================

;WITH HORAS AS
(
    SELECT 0 AS HORA_NUM

    UNION ALL

    SELECT HORA_NUM + 1
    FROM HORAS
    WHERE HORA_NUM < 23
)
INSERT INTO dbo.DIM_HORA
(
    SK_HORA,
    HORA_NUM,
    FRANJA,
    ES_HORA_PICO
)
SELECT
    H.HORA_NUM,
    H.HORA_NUM,

    CASE
        WHEN H.HORA_NUM BETWEEN 0 AND 5
            THEN N'Madrugada'

        WHEN H.HORA_NUM BETWEEN 6 AND 11
            THEN N'Mañana'

        WHEN H.HORA_NUM BETWEEN 12 AND 17
            THEN N'Tarde'

        ELSE N'Noche'
    END,

    0
FROM HORAS H
WHERE NOT EXISTS
(
    SELECT 1
    FROM dbo.DIM_HORA D
    WHERE D.SK_HORA = H.HORA_NUM
)
OPTION (MAXRECURSION 24);
GO

-- =============================================
-- VERIFICAR RESULTADO
-- =============================================

SELECT
    COUNT(*) AS TOTAL_HORAS,
    MIN(HORA_NUM) AS HORA_INICIAL,
    MAX(HORA_NUM) AS HORA_FINAL
FROM dbo.DIM_HORA;
GO

SELECT *
FROM dbo.DIM_HORA
ORDER BY HORA_NUM;
GO
