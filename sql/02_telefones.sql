-- De-para de telefones: clientes_origem (tel1, tel2, fax, celular) -> layout de destino de telefones
-- Saída: codcli, tipo_telefone, contato, telefone, observacao, cpf_cnpj
--
-- Regras:
--   * Mesmo critério do 01_clientes.sql: duplicados são identificados pelos dígitos do
--     documento, e o cliente mantido é o de menor id. Os telefones dos duplicados
--     são aproveitados e ficam no cliente mantido.
--   * Cada coluna da origem vira uma linha (unpivot).
--   * Texto "ramal ..." sai do número e vai para observacao.
--   * Mantém só dígitos, remove zeros à esquerda e o código do país (55).
--   * Descarta números com menos de 8 ou mais de 11 dígitos e números de um dígito repetido.
--   * Mesmo número em mais de uma coluna ou em clientes duplicados vira uma linha só.
--   * tipo_telefone: FAX (coluna fax), CELULAR (9 depois do DDD) ou FIXO.
--   * contato é obrigatório no destino e não existe na origem: usa o nome do cliente.
WITH base AS (
    SELECT
        id,
        COALESCE(NULLIF(TRIM(razao_social), ''), NULLIF(TRIM(nome), '')) AS nome,
        NULLIF(REGEXP_REPLACE(cpf_cnpj, '[^0-9]', '', 'g'), '')          AS doc_digitos,
        CASE WHEN cpf_cnpj ~ '[0-9]' THEN TRIM(cpf_cnpj) END             AS cpf_cnpj,
        tel1, tel2, fax, celular
    FROM clientes_origem
),
grupos AS (
    SELECT *,
           MIN(id) OVER (PARTITION BY COALESCE(doc_digitos, 'sem-doc-' || id)) AS id_mantido
    FROM base
),
clientes AS (
    SELECT
        k.id                                  AS id_mantido,
        ROW_NUMBER() OVER (ORDER BY k.id)     AS codcli,
        k.nome,
        k.cpf_cnpj
    FROM base k
    WHERE k.id IN (SELECT id_mantido FROM grupos)
),
brutos AS (
    SELECT
        g.id_mantido,
        t.origem,
        t.ordem,
        REGEXP_REPLACE(REGEXP_REPLACE(t.valor, '(?i)ramal.*$', ''), '[^0-9]', '', 'g') AS digitos,
        NULLIF(TRIM(SUBSTRING(t.valor FROM '(?i)ramal.*')), '')                         AS observacao
    FROM grupos g
    CROSS JOIN LATERAL (VALUES
        ('tel1',    g.tel1,    1),
        ('tel2',    g.tel2,    2),
        ('fax',     g.fax,     3),
        ('celular', g.celular, 4)
    ) AS t(origem, valor, ordem)
    WHERE t.valor IS NOT NULL
),
limpos AS (
    SELECT
        id_mantido, origem, ordem, observacao,
        CASE WHEN LENGTH(sem_zeros) IN (12, 13) AND sem_zeros LIKE '55%'
             THEN SUBSTRING(sem_zeros FROM 3)
             ELSE sem_zeros END AS fone
    FROM (
        SELECT *, REGEXP_REPLACE(digitos, '^0+', '') AS sem_zeros
        FROM brutos
    ) x
),
validos AS (
    SELECT *
    FROM limpos
    WHERE LENGTH(fone) BETWEEN 8 AND 11
      AND fone !~ '^(\d)\1+$'
),
unicos AS (
    SELECT DISTINCT ON (id_mantido, fone) *
    FROM validos
    ORDER BY id_mantido, fone, ordem
)
SELECT
    c.codcli,
    CASE
        WHEN u.origem = 'fax' THEN 'FAX'
        WHEN (LENGTH(u.fone) = 11 AND SUBSTRING(u.fone FROM 3 FOR 1) = '9')
          OR (LENGTH(u.fone) = 9  AND LEFT(u.fone, 1) = '9') THEN 'CELULAR'
        ELSE 'FIXO'
    END           AS tipo_telefone,
    c.nome        AS contato,
    u.fone        AS telefone,
    u.observacao,
    c.cpf_cnpj
FROM unicos u
JOIN clientes c ON c.id_mantido = u.id_mantido
ORDER BY c.codcli, u.ordem;
