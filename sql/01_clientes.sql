-- De-para: clientes_origem -> layout de destino de clientes
-- Tratamentos: nome, documento, tipo, data, sexo, CEP, bairro, duplicados e status.
WITH base AS (
    SELECT
        id,
        COALESCE(NULLIF(TRIM(razao_social), ''), NULLIF(TRIM(nome), '')) AS nome,
        NULLIF(REGEXP_REPLACE(cpf_cnpj, '[^0-9]', '', 'g'), '')          AS doc_digitos,
        CASE WHEN cpf_cnpj ~ '[0-9]' THEN TRIM(cpf_cnpj) END             AS cpf_cnpj,
        COALESCE(NULLIF(TRIM(pessoa), ''), 'F')                          AS tipo,
        NULLIF(TRIM(rg_ie), '')                                          AS rg_ie,
        CASE WHEN TRIM(data_nasc) ~ '^\d{2}/\d{2}/\d{4}$'
             THEN TO_DATE(TRIM(data_nasc), 'DD/MM/YYYY') END             AS data_nasc,
        CASE WHEN UPPER(TRIM(sexo)) IN ('M', 'F')
             THEN UPPER(TRIM(sexo)) END                                  AS sexo,
        CASE WHEN TRIM(cep) ~ '^\d{5}-\d{3}$' THEN TRIM(cep) END         AS cep,
        NULLIF(TRIM(REPLACE(bairro, '–', '-')), '')                      AS bairro,
        NULLIF(TRIM(cidade), '')                                         AS cidade,
        NULLIF(TRIM(uf), '')                                             AS uf
    FROM clientes_origem
),
dedup AS (
    SELECT *,
           ROW_NUMBER() OVER (
               PARTITION BY COALESCE(doc_digitos, 'sem-doc-' || id)
               ORDER BY id
           ) AS rn
    FROM base
)
SELECT
    ROW_NUMBER() OVER (ORDER BY id) AS codcli,
    nome,
    nome                            AS fantasia,
    tipo,
    cpf_cnpj,
    rg_ie,
    data_nasc,
    sexo,
    cep,
    bairro,
    cidade,
    uf,
    1                               AS status   -- origem sem status: todos ativos
FROM dedup
WHERE rn = 1
ORDER BY codcli;
