
USE DW_HOSPITAL;
GO

BEGIN TRY
    BEGIN TRANSACTION;

    UPDATE dbo.DIM_SERVICIO
    SET
        TIPO_SERVICIO =
            CASE
                WHEN UPPER(DS_ORI_ATE) LIKE '%HOSPITALIZACION%'
                    THEN 'HOSPITALIZACION'

                WHEN UPPER(DS_ORI_ATE) LIKE '%EMERGENCIA%'
                    THEN 'EMERGENCIA'

                WHEN UPPER(DS_ORI_ATE) LIKE '%LABORATORIO%'
                  OR UPPER(DS_ORI_ATE) LIKE '%LAB %'
                    THEN 'LABORATORIO'

                WHEN UPPER(DS_ORI_ATE) LIKE '%RADIOLOGIA%'
                    THEN 'RADIOLOGIA'

                WHEN UPPER(DS_ORI_ATE) LIKE '%CONSULTA%'
                    THEN 'CONSULTA'

                WHEN UPPER(DS_ORI_ATE) LIKE '%FISIOTERAPIA%'
                    THEN 'FISIOTERAPIA'

                WHEN UPPER(DS_ORI_ATE) LIKE '%FARMACO%'
                    THEN 'FARMACIA'

                WHEN UPPER(DS_ORI_ATE) LIKE '%PREVENGA%'
                  OR UPPER(DS_ORI_ATE) LIKE '%AMBULATORIO%'
                    THEN 'AMBULATORIO'

                ELSE 'OTRO'
            END,

        SEDE =
            CASE
                WHEN UPPER(DS_ORI_ATE) LIKE '%CONDADO%'
                  OR UPPER(DS_ORI_ATE) LIKE '%CONCEPCION%'
                    THEN 'CONDADO CONCEPCION'

                WHEN UPPER(DS_ORI_ATE) LIKE '%CAYALA%'
                  OR UPPER(DS_ORI_ATE) LIKE '%CARDALES%'
                    THEN 'CARDALES CAYALA'

                WHEN UPPER(DS_ORI_ATE) LIKE '%XELA%'
                    THEN 'XELA'

                WHEN UPPER(DS_ORI_ATE) LIKE '%ESCUINTLA%'
                    THEN 'ESCUINTLA'

                WHEN UPPER(DS_ORI_ATE) LIKE '%NARANJO%'
                    THEN 'NARANJO'

                WHEN UPPER(DS_ORI_ATE) LIKE '%VILLA HERMOSA%'
                    THEN 'VILLA HERMOSA'

                WHEN UPPER(DS_ORI_ATE) LIKE '%ROOSEVELT%'
                    THEN 'ROOSEVELT'

                WHEN UPPER(DS_ORI_ATE) LIKE '%SAN LUCAS%'
                    THEN 'SAN LUCAS'

                WHEN UPPER(DS_ORI_ATE) LIKE '%SAN CRISTOBAL%'
                  OR UPPER(DS_ORI_ATE) LIKE '%MIX SAN%'
                    THEN 'SAN CRISTOBAL'

                WHEN UPPER(DS_ORI_ATE) LIKE '%SANTA CLARA%'
                    THEN 'SANTA CLARA'

                WHEN UPPER(DS_ORI_ATE) LIKE '%ATANASIO%'
                    THEN 'ATANASIO TZUL'

                WHEN UPPER(DS_ORI_ATE) LIKE '%METRONORTE%'
                    THEN 'METRONORTE'

                WHEN UPPER(DS_ORI_ATE) LIKE '%AMERICAS%'
                    THEN 'LAS AMERICAS'

                WHEN UPPER(DS_ORI_ATE) LIKE '%LA QUINTA%'
                    THEN 'LA QUINTA'

                ELSE 'CENTRAL'
            END,

        REQUIERE_INTERNAMIENTO =
            CASE
                WHEN UPPER(DS_ORI_ATE) LIKE '%HOSPITALIZACION%'
                    THEN 1
                ELSE 0
            END,

        CATEGORIA =
            CASE
                WHEN UPPER(DS_ORI_ATE) LIKE '%HOSPITALIZACION%'
                  OR UPPER(DS_ORI_ATE) LIKE '%EMERGENCIA%'
                  OR UPPER(DS_ORI_ATE) LIKE '%FISIOTERAPIA%'
                    THEN 'TRATAMIENTO'

                WHEN UPPER(DS_ORI_ATE) LIKE '%LABORATORIO%'
                  OR UPPER(DS_ORI_ATE) LIKE '%LAB %'
                  OR UPPER(DS_ORI_ATE) LIKE '%RADIOLOGIA%'
                    THEN 'DIAGNOSTICO'

                WHEN UPPER(DS_ORI_ATE) LIKE '%CONSULTA%'
                    THEN 'CONSULTA'

                ELSE 'APOYO'
            END,

        ACTIVO = 1;

    COMMIT TRANSACTION;

    PRINT 'DIM_SERVICIO actualizada correctamente';

END TRY
BEGIN CATCH

    IF @@TRANCOUNT > 0
        ROLLBACK TRANSACTION;

    THROW;

END CATCH;
GO
