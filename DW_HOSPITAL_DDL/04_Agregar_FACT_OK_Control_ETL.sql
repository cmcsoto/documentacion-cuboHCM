/*
    Agrega FACT_OK como estado permitido en ctl.ETL_CARGAS.
    No cambia estados ni filas existentes. Si la restricción actual difiere de
    la verificada, el script se detiene para evitar sobrescribir otros cambios.
*/
USE [DW_HOSPITAL_STAGING];
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;
SET LOCK_TIMEOUT 5000;

DECLARE @DEFINICION nvarchar(max);
DECLARE @DEFINICION_ESPERADA nvarchar(max) =
    N'([ESTADO]=''CANCELADA'' OR [ESTADO]=''ERROR'' OR [ESTADO]=''STG_OK'' OR [ESTADO]=''VALIDANDO'' OR [ESTADO]=''RAW_OK'' OR [ESTADO]=''CARGANDO_RAW'' OR [ESTADO]=''INICIADA'')';

BEGIN TRY
    BEGIN TRANSACTION;

    SELECT @DEFINICION = definition
    FROM sys.check_constraints
    WHERE parent_object_id = OBJECT_ID(N'ctl.ETL_CARGAS', N'U')
      AND name = N'CK_ETL_CARGAS_ESTADO'
      AND is_disabled = 0
      AND is_not_trusted = 0;

    IF @DEFINICION IS NULL
        THROW 51210, N'No se encontró la restricción habilitada y validada; no se modificó.', 1;

    IF CONVERT(varbinary(max), @DEFINICION) <> CONVERT(varbinary(max), @DEFINICION_ESPERADA)
        THROW 51211, N'La restricción cambió desde la revisión; no se modificó.', 1;

    ALTER TABLE ctl.ETL_CARGAS DROP CONSTRAINT CK_ETL_CARGAS_ESTADO;

    ALTER TABLE ctl.ETL_CARGAS WITH CHECK ADD CONSTRAINT CK_ETL_CARGAS_ESTADO
        CHECK (ESTADO IN ('INICIADA', 'CARGANDO_RAW', 'RAW_OK', 'VALIDANDO',
                          'STG_OK', 'ERROR', 'CANCELADA', 'FACT_OK'));

    COMMIT TRANSACTION;

    SELECT N'FACT_OK agregado; estados existentes conservados.' AS Resultado;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0
        ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
