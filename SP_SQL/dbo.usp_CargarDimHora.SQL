
USE DW_HOSPITAL;
GO

CREATE OR ALTER PROCEDURE dbo.usp_CargarDimHora
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @FILAS_INSERTADAS INT = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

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
            WHERE D.HORA_NUM = H.HORA_NUM
        )
        OPTION (MAXRECURSION 24);

        SET @FILAS_INSERTADAS = @@ROWCOUNT;

        COMMIT TRANSACTION;

        SELECT
            'OK' AS ESTADO,
            @FILAS_INSERTADAS AS FILAS_INSERTADAS;

    END TRY
    BEGIN CATCH

        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;

        THROW;

    END CATCH
END;
GO
