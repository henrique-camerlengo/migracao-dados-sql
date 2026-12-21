# Migração de dados com SQL (PostgreSQL)

Projeto de portfólio que mostra como transformar dados de um sistema legado, cheios de sujeira, em um formato padronizado de destino, usando apenas SQL. Cobre três cargas: **clientes**, **telefones** e **produtos**.

> **Todos os dados deste repositório são fictícios.** Nenhum dado real de cliente foi usado. A "sujeira" do CSV foi criada de propósito para reproduzir problemas comuns em migrações reais.

## Problema

Bases legadas costumam chegar com documentos mascarados de forma quebrada, datas em formatos misturados, CEPs inválidos, nomes vazios, registros duplicados e campos obrigatórios que não existem na origem. Antes de carregar no sistema novo, tudo isso precisa ser tratado e validado.

## Solução

Scripts SQL de de-para (origem → layout de destino) que limpam e padronizam os campos, removem duplicados e preenchem os campos obrigatórios que faltam, deixando o resultado pronto para exportar e carregar:

- `01_clientes.sql`: cadastro de clientes
- `02_telefones.sql`: uma linha por telefone, com o mesmo critério de duplicados do 01
- `03_produtos.sql`: produtos, com limpeza de códigos e conferências antes da carga

## Tratamentos aplicados

### Clientes

| Campo | Problema na origem | Tratamento |
|---|---|---|
| `nome` | Vazio quando é pessoa jurídica | `COALESCE(NULLIF(TRIM(razao_social),''), NULLIF(TRIM(nome),''))` |
| `cpf_cnpj` | Máscara sem dígitos (`   .   .   -  `) | Vira `NULL` se não houver nenhum dígito |
| `tipo` | Vazio | Padrão `'F'` (pessoa física) |
| `data_nasc` | Formatos misturados (`1985-03-12`, `15-08-1992`, vazio) | Converte só se casar com `dd/mm/aaaa` (regex + `TO_DATE`), senão `NULL` |
| `sexo` | Minúsculo, vazio ou inválido | Aceita só `M`/`F`, em maiúsculo |
| `cep` | Sem hífen, curto, com letras | Aceito só no formato `99999-999`, senão `NULL` |
| `bairro` | Travessão (`–`) causa erro de encoding UTF8 → LATIN1 | `REPLACE` por hífen simples |
| duplicados | Mesmo cliente repetido | `ROW_NUMBER()` particionado pelos dígitos do documento |
| `codcli` | Não existe no destino | Gerado com `ROW_NUMBER()` |
| `status` | Campo obrigatório que não existe na origem | Fixo em `1` (ativo) |

### Telefones

| Origem | Destino |
|---|---|
| `(11) 3000-0003 ramal 22` | `1130000003`, com `observacao = ramal 22` |
| `+55 11 99000-0002` e `5511990000019` | `11990000002` e `11990000019` (CELULAR) |
| `1111111111`, `(11)`, `00`, `N/D` | descartados |
| mesmo número em `tel1`, `tel2` e `fax` | uma linha só |
| coluna `fax` | `tipo_telefone = FAX` |
| telefones do cliente duplicado | aproveitados no cliente mantido |

![Resultado do 02_telefones.sql no DBeaver](docs/telefone.png)

### Produtos

| Origem | Destino |
|---|---|
| `1003-D_` e `10010A` | `100300` e `100100` (hífen removido, letras do final viram 0) |
| `1.250,00` e `R$ 9,90` | `1250.00` e `9.90` |
| estoque `-3` ou `abc` | `0.00` |
| `7.89E+12`, `0000000000000`, `SEM GTIN` | `codbarras = NULL` |
| descrição vazia | `SEM DESCRICAO` |
| situação `I`, `INATIVO`, `N` | `status = 0` |
| código repetido depois da limpeza | fica o primeiro; as conferências listam conflitos |

![Resultado do 03_produtos.sql no DBeaver](docs/produtos.png)

## Stack

PostgreSQL, DBeaver (ou psql).

## Estrutura

```
migracao-dados-sql/
├── README.md
├── .gitignore
├── dados_exemplo/
│   ├── clientes_origem.csv   # 20 registros fictícios e propositalmente sujos (inclui telefones)
│   └── produtos_origem.csv   # 21 produtos fictícios e propositalmente sujos
├── sql/
│   ├── 00_setup.sql          # cria a tabela de origem de clientes e explica a carga
│   ├── 00_setup_produtos.sql # cria a tabela de origem de produtos
│   ├── 01_clientes.sql       # SELECT de de-para com todos os tratamentos
│   ├── 02_telefones.sql      # telefones: uma linha por número, limpos e sem repetição
│   └── 03_produtos.sql       # produtos: códigos, deduplicação e conferências
└── docs/                     # prints do resultado (sem dados reais)
```

## Como rodar

1. Crie um banco local (ex.: `migracao_demo`).
2. Execute `sql/00_setup.sql` para criar a tabela `clientes_origem`.
3. Carregue o CSV:
   - **psql:** `\copy clientes_origem FROM 'dados_exemplo/clientes_origem.csv' WITH (FORMAT csv, HEADER true, DELIMITER ';', ENCODING 'UTF8')`
   - **DBeaver:** botão direito na tabela → *Importar dados* → CSV (delimitador `;`, cabeçalho ligado, UTF-8).
4. Execute `sql/01_clientes.sql` e compare o resultado com o CSV de origem.
5. Execute `sql/02_telefones.sql` e confira o resultado.
6. Para os produtos, execute `sql/00_setup_produtos.sql`, importe `dados_exemplo/produtos_origem.csv` na tabela `produtos_origem` e rode `sql/03_produtos.sql` (no DBeaver, Alt + X abre uma aba para cada resultado).

Resultados esperados:

- `01_clientes.sql`: 19 linhas (o cliente duplicado `MARIA SILVA` é removido)
- `02_telefones.sql`: 29 linhas (15 clientes com telefone válido)
- `03_produtos.sql`: 19 linhas (de 21 na origem)

## Exemplo antes e depois (clientes)

**Antes (origem, 20 registros):**

![Dados de origem no DBeaver](docs/antes.png)

**Depois (destino, 19 registros):**

![Resultado da migração no DBeaver](docs/resultado.png)

| Origem | Destino |
|---|---|
| `nome` vazio, `razao_social = PADARIA PÃO QUENTE LTDA` | `nome = PADARIA PÃO QUENTE LTDA` |
| `cpf_cnpj = "   .   .   -  "` | `cpf_cnpj = NULL` |
| `data_nasc = 1985-03-12` | `data_nasc = NULL` (formato fora do padrão) |
| `cep = 10000000` | `cep = NULL` (sem hífen) |
| `bairro = Centro – Sul` | `bairro = Centro - Sul` |

## Aprendizados

- Organizar e padronizar os dados antes de migrar: cada campo tem um formato esperado no destino, e o que não segue o padrão vira `NULL` em vez de ir sujo para o sistema novo.
- Quando o destino exige um campo que a origem não tem (como `status` e `contato`) ou até mesmo algum outro valor, defino um valor padrão e deixo isso documentado.
- Limpar também pode criar problemas: ao trocar letras do final dos códigos de produto por `0`, dois produtos diferentes ficaram com o mesmo código. Por isso criei conferências (contagem origem × destino e códigos em conflito). Também podem ocorrer problemas semelhantes ao realizar a troca de um número do código por `0`, o que pode acarretar falta de dados.
- Uma conversão sem proteção derruba a consulta inteira (por isso a regex antes do `TO_DATE`), e datas inexistentes como 31/02 ainda precisam de tratamento.

## Próximos passos

- [x] `02_telefones.sql`: separar `tel1`, `tel2`, `fax` e `celular` em linhas de telefone
- [x] `03_produtos.sql`: limpeza de códigos de produto e deduplicação
- [x] Queries de conferência (contagem origem × destino), incluídas no `03_produtos.sql`
- [ ] Validar datas inexistentes no calendário (ex.: 31/02)
- [ ] Validar o dígito verificador do código de barras (EAN-13)
- [ ] Criar uma view única com a regra de duplicados, usada pelo 01 e pelo 02
