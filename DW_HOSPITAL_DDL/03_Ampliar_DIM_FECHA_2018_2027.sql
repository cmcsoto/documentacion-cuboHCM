/*
    Agrega únicamente fechas faltantes de 2018 a 2027, sin actualizar las
    existentes. Los nuevos feriados quedan en 0 hasta validar el calendario
    oficial de Guatemala. Este script modifica DW_HOSPITAL al ejecutarse.
*/
USE [DW_HOSPITAL];
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @FECHA_INICIO date = '20180101';
DECLARE @FECHA_FIN date = '20271231';
DECLARE @FILAS_INSERTADAS int;
DECLARE @ESPERADAS int = DATEDIFF(day, @FECHA_INICIO, @FECHA_FIN) + 1;

BEGIN TRY
    BEGIN TRANSACTION;

    ;WITH CALENDARIO AS
    (
        SELECT @FECHA_INICIO AS FECHA
        UNION ALL
        SELECT DATEADD(day, 1, FECHA)
        FROM CALENDARIO
        WHERE FECHA < @FECHA_FIN
    )
    INSERT INTO dbo.DIM_FECHA
    (
        SK_FECHA, FECHA, ANIO, MES, NOMBRE_MES, TRIMESTRE, SEMANA_ANIO,
        DIA, DIA_SEMANA_NUM, DIA_SEMANA, ES_FIN_SEMANA, ES_FERIADO_GT
    )
    SELECT
        CONVERT(int, CONVERT(char(8), C.FECHA, 112)),
        C.FECHA,
        YEAR(C.FECHA),
        MONTH(C.FECHA),
        CASE MONTH(C.FECHA)
            WHEN 1 THEN N'Enero' WHEN 2 THEN N'Febrero' WHEN 3 THEN N'Marzo'
            WHEN 4 THEN N'Abril' WHEN 5 THEN N'Mayo' WHEN 6 THEN N'Junio'
            WHEN 7 THEN N'Julio' WHEN 8 THEN N'Agosto' WHEN 9 THEN N'Septiembre'
            WHEN 10 THEN N'Octubre' WHEN 11 THEN N'Noviembre' ELSE N'Diciembre'
        END,
        DATEPART(quarter, C.FECHA),
        DATEPART(iso_week, C.FECHA),
        DAY(C.FECHA),
        D.DIA_SEMANA_NUM,
        CASE D.DIA_SEMANA_NUM
            WHEN 1 THEN N'Lunes' WHEN 2 THEN N'Martes' WHEN 3 THEN N'Miércoles'
            WHEN 4 THEN N'Jueves' WHEN 5 THEN N'Viernes' WHEN 6 THEN N'Sábado'
            ELSE N'Domingo'
        END,
        CASE WHEN D.DIA_SEMANA_NUM IN (6, 7) THEN 1 ELSE 0 END,
        0
    FROM CALENDARIO AS C
    CROSS APPLY
    (
        SELECT ((DATEDIFF(day, CONVERT(date, '19000101', 112), C.FECHA) % 7) + 7) % 7 + 1 AS DIA_SEMANA_NUM
    ) AS D
    WHERE NOT EXISTS
    (
        SELECT 1
        FROM dbo.DIM_FECHA AS F WITH (UPDLOCK, HOLDLOCK)
        WHERE F.FECHA = C.FECHA
    )
    OPTION (MAXRECURSION 0);

    SET @FILAS_INSERTADAS = @@ROWCOUNT;

    IF (SELECT COUNT_BIG(*) FROM dbo.DIM_FECHA
        WHERE FECHA >= @FECHA_INICIO AND FECHA <= @FECHA_FIN) <> @ESPERADAS
        THROW 51200, N'El calendario no cubre completamente el rango solicitado.', 1;

    COMMIT TRANSACTION;

    SELECT @FILAS_INSERTADAS AS FILAS_INSERTADAS,
           @FECHA_INICIO AS FECHA_INICIO,
           @FECHA_FIN AS FECHA_FIN,
           @ESPERADAS AS FECHAS_EN_RANGO;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0
        ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
