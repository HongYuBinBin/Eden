#import "/config.typ": template, tufted, base
#import "/lib/review.typ": *
#show: template.with(title: "NbFrame & NbForge (Disulphide and sequence-encoded conformational priors guide nanobody structure prediction)")

#let src = "code/"
#let C1 = rgb("#b3261e")
#let C2 = rgb("#1f4f8a")
#let C3 = rgb("#0f7a4a")
#let C4 = rgb("#6b3fa0")
#let C5 = rgb("#c76a00")

= NbFrame & NbForge (Disulphide and sequence-encoded conformational priors guide nanobody structure prediction)

_Disulphide and sequence-encoded conformational priors guide nanobody structure prediction_

2026-12-04 작성. Montader Ali, Mateusz Jaskolowski, Matthew Greenig, Tung H. Nguyen, Mia Crnogaj, Eva Smorodina, Aubin Ramon, Haowen Zhao, Monica L. Fernández-Quintero, Elodie Ghedin, Victor Greiff, Pietro Sormanni (Cambridge · Imperial · Oslo · NIAID/NIH · Scripps). #link("https://doi.org/10.64898/2026.02.13.705647")[bioRxiv 10.64898/2026.02.13.705647], 2026-02-13 게시, CC BY 4.0.

#callout("✏️", [
  _이 글은 내가 논문을 제대로 이해하려고 쓴 요약이라 틀린 곳이 있을 수 있다. 피드백은 언제든 환영한다._ 본문·표·부록은 bioRxiv *v1* 전문을 2026-12-04에 읽었다. 그림은 같은 판의 HTML 래스터(1,280px)에서 땄고, 논문이 CC BY 4.0이라 그 위에 직접 주석을 달았다. 코드 대조 기준은 #link("https://github.com/Mateusz-Jaskolowski/NbFrame")[Mateusz-Jaskolowski/NbFrame] \[2\]의 `1834111`\(2026-09-23, Apache 2.0)과 #link("https://gitlab.doc.ic.ac.uk/sormanni-lab/nbforge")[sormanni-lab/nbforge] \[3\]의 `main`\(Apache 2.0)이다. 확률 재계산에는 저장소가 함께 공개한 929개 구조 표만 썼고, 로지스틱 회귀는 저장소의 직렬화 모델을 불러오지 않고 공개된 계수만으로 따로 구현해 맞춰 봤다.
])

== 💡 Highlights

#callout("💡", kind: "highlight", [
  - 나노바디 HCDR3가 프레임워크에 접히는지(*kinked*) 뻗는지(*extended*)를 *프레임워크 서열만으로* 맞히는 분류기 NbFrame을 만든다. 특성은 위치-아미노산 쌍 *20개*, 테스트 *100개* 에서 정확도 *86%*, ROC-AUC *0.939*.
  - 그 사전지식을 학습 데이터 필터로 써서 경량 폴딩 모델 NbForge를 만든다. AlphaFold2 *구조 모듈 8층* 뿐이고 MSA도 템플릿도 Evoformer도 없다. 추론은 CPU·GPU 모두 *1초 미만*, AF3·Boltz1은 MSA 없이도 *약 40초*.
  - HCDR3 중앙값 RMSD는 NbForge *2.95 Å* 로 AF3 *2.95 Å* 와 같고 Boltz1 *3.39 Å* 보다 낫다. 다만 프레임워크는 *0.72 Å* 로 AF3 *0.70*, Boltz1 *0.65* 에 진다.
  - 비정규 이황화 결합 회수에서 갈린다. AF3 *14/15*, NbForge *13/15*, Boltz1 *11/15*, 같은 체급인 NBB2는 *4/15*. 라이브러리 규모에서도 NbForge *76.4% · 78.4%* 대 NBB2 *34.8% · 44.1%*.
  - 저장소가 929개 구조 표를 통째로 공개한 덕에 논문의 중심 수식을 *직접 구현으로 전부 재현*했다(최대 오차 *3×10#super[−10]*). 그러면서 Table 6이 인쇄한 평균·표준편차로는 그 수식이 *재현되지 않고*\(최대 오차 0.41), 같은 분류기의 라벨 개수가 논문 안에서 *세 번 다르게* 적히며, §4.1이 쓰는 문턱 *0.7/0.3* 이 다른 어디와도 맞지 않는다는 것도 드러났다.
])

== 1. Introduction

=== 1.1 RMSD가 같아도 다른 단백질일 수 있다

나노바디는 낙타과 동물이 만드는 단일 도메인 항체다. 경쇄가 없어서 약 15 kDa로 작고, 그만큼 접근하기 어려운 에피토프까지 닿는다. 그런데 결합을 사실상 결정하는 것은 세 개의 가변 루프 중 HCDR3 하나다. 일반 항체보다 평균적으로 길고, 가장 다양하며, 항원 접촉의 가장 큰 몫을 가져간다.

#callout("✏️", kind: "define", [
  *HCDR3 blueprint* — 루프가 도메인에 대해 어디에 놓이느냐를 가르는 두 가지 큰 배치. *kinked* 는 루프가 몸통 쪽으로 꺾여 돌아와 FR2 표면에 달라붙는 것이고, *extended* 는 바깥 용매로 뻗어 나가는 것이다. 좌표가 조금 흔들리는 문제가 아니라 포장 방식 자체가 다른 두 해법이라, 둘을 바꿔 예측하면 파라토프 모양이 통째로 달라진다.
])

구조 예측 모델은 보통 RMSD 하나로 평가된다.#footnote[*RMSD* — 예측 구조와 실험 구조를 겹친 뒤 원자별 거리의 제곱평균제곱근. 낮을수록 좋다. 여기서는 프레임워크를 먼저 겹친 다음 영역별로 잰다.] 그런데 RMSD는 연속량이라, 모델이 kinked를 extended로 잘못 잡아도 숫자상으로는 그럭저럭 나올 수 있다. 논문의 출발점이 여기다. 나노바디 모델링은 순수한 좌표 최적화 문제가 아니라 *섞인 추론 문제* 라는 것 — 소수의 이산적 결정(루프가 어느 blueprint인가, 어느 시스테인끼리 이황화 결합을 맺는가)을 맞춘 다음, 그 제약 안에서 연속 자유도를 푸는 문제다.

그렇다면 질문은 이렇게 된다. *그 이산적 결정을 서열만 보고 미리 알 수 있을까? 알 수 있다면 모델에 어떻게 집어넣을까?*

=== 1.2 배경: 경쇄가 없다는 사실이 만드는 것

일반 항체 V#sub[H]는 V#sub[L]과 짝을 이루고, 그 경계면은 소수성 잔기들로 덮인다. 나노바디에는 짝이 없어서 그 면이 용매에 그대로 드러난다. 그래서 V#sub[HH] 프레임워크는 FR2가 더 친수성으로 바뀌는 적응을 보이고#footnote[이 자리가 이른바 V#sub[HH] tetrad다. AHo 번호로 44·54 가 바로 그 소수성 자리이고, NbFrame의 특성과 hallmark가 둘 다 여기에 몰려 있다.], 동시에 HCDR3가 접혀 돌아와 그 면을 덮어 주는 길이 열린다. kinked가 생기는 물리적 이유가 이것이다.

두 번째 축은 비정규 이황화 결합(NCDB)이다. 보존된 도메인 내 이황화(AHo 23–106) 말고 시스테인이 더 있는 경우로, 라마 야생형 레퍼토리의 *25% 이상* 이 CDR3 시스테인이 관여하는 NCDB를 갖는다 \[4\]. 이 결합은 긴 루프를 공유 결합으로 묶어 미리 형태를 고정한다. 즉 blueprint와 NCDB는 *거의 직교하는 두 개의 이산 제약* 이다.

=== 1.3 이 논문이 하는 일

- *NbFrame* — HCDR3 blueprint 분류기 두 개
  - 구조 분류기: 기하 특성 *6개* → 수동 라벨 *100개* 로 학습 → 테스트 *100개* 에서 정확도 *94%*, ROC-AUC *0.994*
  - 서열 분류기: 프레임워크 hallmark *20개*\(AHo 위치 *10개*) → 구조 분류기의 소프트 라벨 *829개* 로 학습 → 정확도 *86%*, ROC-AUC *0.939*
- *NbForge* — 경량 V#sub[HH] 폴딩 모델
  - 구조: ABodyBuilder3 \[9\] 계열, AlphaFold2 *구조 모듈 8층* + pLDDT 헤드. 입력은 서열 하나뿐
  - 손실: 좌표 손실 + *이황화 기하 손실 5개 항*
  - 데이터: naïve 라이브러리 *2,200만* \[5\] → NbFrame 필터 → *154,115* → 접고 거른 *58,575* 로 자가 증류
- *벤치마크 제안* — RMSD만이 아니라 *blueprint 회수율* 과 *NCDB 회수율* 을 같이 보고하자

== 2. Method

=== 2.1 "접혔다"를 구조에서 어떻게 정의하나?

SAbDab \[6\]에서 V#sub[HH] 구조 *1,056개* 를 받아, 기준 나노바디(PDB 2P49 사슬 B)#footnote[배포된 기준 파일 이름은 `reference_VHH_PDB-2p45-chainB.pdb` 다. 본문과 파일 중 한쪽이 오타인데 어느 쪽인지는 가릴 수 없었다. 겹침의 기준 구조라 재현에는 영향이 있다. 비슷하게 §4.1은 최대 SASA를 "Gly-X-Gly 삼펩타이드"에서 얻었다고 적지만 `structure_config.py`의 `MAX_SASA_VALUES` 주석은 "Tien et al., 2013 \(Ala-X-Ala context)"라 적는다 — 참조 상태가 다르면 값도 다르다.]에 프레임워크만으로 겹친 뒤 RMSD 2.0 Å을 넘는 *51개* 를 버려 1,005개를 남긴다. 다시 HCDR1+2+3 서열이 같은 것을 하나로 묶어 최종 *929개* 가 된다. PDB ID가 "9"로 시작하는 *100개* 는 시간 분할 테스트셋으로 떼어 놓는다.

#ev("f2-top")[특성은 여섯 개다]. HCDR3 양쪽 끝의 가상 결합각·비틀림각 네 개(#hl(1)[$alpha_N, tau_N, alpha_C, tau_C$]), HCDR3–FR2 접촉 밀도, 그리고 FR2 핵심 자리(AHo 44·54)의 상대 용매 접근도.

여기서 이 논문이 솔직한 대목이 나온다. 여섯 차원에서 가우시안 혼합 모델로 군집을 나누고 각 군집에서 50개씩 뽑아 눈으로 라벨을 붙였더니, *군집과 사람 판단이 20개에서 엇갈렸다.* 그리고 엇갈린 20개 중 *15개* 가 "각도는 kinked인데 FR2 접촉이 0인" 경우였다. 군집은 각도를 봤고 사람은 접촉을 봤다는 뜻이다. 저자들은 사람 쪽을 택했다 — kinked의 정의에 *실제 접촉* 을 요구한 것이다.

#wide-fig-mn("f2-top", "imgs/f2-top.png", "NbFrame 구조 분류기와 서열 분류기",
  "NbFrame의 두 분류기. 구조 쪽은 기하 특성 6개, 서열 쪽은 프레임워크 hallmark 20개를 쓴다.",
  [Figure 2A–C, Ali 외 2026 \[1\], #link("https://doi.org/10.64898/2026.02.13.705647")[10.64898/2026.02.13.705647], CC BY 4.0. 마커와 손글씨는 리뷰어가 덧붙임.])

=== 2.2 서열만으로 그걸 맞힐 수 있나? (NbFrame 서열 분류기)

프레임워크 위치마다 (위치, 아미노산) 조합을 세어 kinked와 extended 사이의 로그 빈도비를 구한다. Fisher 검정 _p_ < 0.05 와 관측 30개 이상을 통과한 조합 중, 라벨과의 상관 × 구조 분류기 확률과의 상관이 가장 큰 *20개* 를 hallmark로 고른다. #hl(2)[선택된 자리는 FR1 12·15·17, FR2 44·51·54·56, FR3 85·103·107 — 열 자리뿐이고 CDR은 일부러 전부 뺐다.]#footnote[CDR을 빼는 이유를 Methods가 직접 적는다. 합성·엔지니어링된 V#sub[HH]는 CDR 서열이 자연 분포와 달라서, CDR을 쓰면 분류기가 "이 라이브러리 출신인가"를 배우게 된다. 라이브러리 심사에 쓰려고 만든 도구라면 이 선택이 맞다.]

가장 센 신호는 FR2 44번이다. 거기에 페닐알라닌이 오면 log#sub[2]FC *+1.72*\(kinked 쪽), 타이로신이 오면 *−2.77*\(extended 쪽)이다. 54번 글라이신 *+2.21*, 51번 글루타민 *−2.63*, 107번 알라닌 *+1.20* 이 뒤를 잇는다.

#ev("seq-encode")[인코딩이 특이하다]. 서열이 그 자리에 그 아미노산을 갖고 있으면 feature 값은 *그 hallmark의 log#sub[2]FC 값 자체* 가 되고, 아니면 0이다. 그러니까 로지스틱 회귀가 보는 것은 "있다/없다"가 아니라 "있다면 얼마나 치우친 증거인가"다.

#html.elem("div", attrs: (class: "decode"))[
  $ P(#text(fill: C2)[kinked]) = sigma(b + sum_(j=1)^(20) #text(fill: C1)[$w_j$] dot (#text(fill: C3)[$x_j$] - mu_j) / sigma_j ) $

  #html.elem("div", attrs: (class: "cases"))[
    #table(columns: 2, stroke: none, align: left,
      [$#text(fill: C3)[$x_j$] = #text(fill: C5)[$log_2 "FC"_j$]$], [서열이 위치 _p_#sub[j]에 _a_#sub[j]를 가지면],
      [$#text(fill: C3)[$x_j$] = 0$], [아니면],
    )
  ]
]

#wide[
  #table(columns: 5, stroke: none, align: left,
    table.header([*항*], [*뜻*], [*값이 어디서 오나*], [*코드*], [*확인*]),
    table.hline(),
    [#text(fill: C1)[$w_j$]], [학습된 계수 20개], [`sequence_classifier_lr_2026-01-19.joblib`], [`sequence_predictor.py` L221–223], [—],
    [#text(fill: C5)[$log_2 "FC"_j$]], [kinked/extended 빈도비], [Table 7 (20행)], [metadata JSON `hallmarks`], [20개 전부 일치],
    [#text(fill: C3)[$x_j$]], [있으면 FC, 없으면 0], [§4.1 수식], [`sequence_predictor.py` L206–215], [일치],
    [$mu_j, sigma_j$], [학습셋 표준화], [§4.1], [`scaler.transform`], [—],
    [$b$], [절편], [구조 쪽은 *−0.352*], [metadata `intercept`], [일치],
  )
]

#code-panel(read(src + "sequence_predictor.py"), ((204, 223),),
  marks: (), badges: ("206": 2), anchors: ("206": "seq-encode"))

=== 2.3 NbFrame은 NbForge의 어디에 들어가는가?

여기가 이 글에서 가장 짚고 싶은 자리다. 초록은 "서열만으로 blueprint를 예측할 수 있어 모델링 중에 명시적 제약을 걸 수 있다"고 적는다. 그런데 코드를 보면 NbFrame은 *추론을 제약하지 않는다.*

배포되는 CLI에서 `--nbframe`은 기본이 꺼져 있고, 켜도 하는 일은 *이미 예측이 끝나고 PDB를 쓴 뒤* 그 구조와 입력 서열에 점수를 매겨 요약 CSV에 두 열을 더하는 것뿐이다. NbFrame이 실제로 개입하는 곳은 #ev("funnel")[*학습 데이터를 고르는 체*] 다.

#wide-fig-mn("funnel", "imgs/funnel.png", "자가 증류 데이터가 만들어지는 과정",
  "NbFrame은 추론이 아니라 학습 데이터 선별에 들어간다. 마지막 단계의 두 숫자를 더하면 정확히 들어맞는다.",
  [리뷰어가 그림. 수치는 Ali 외 2026 \[1\] §2와 §4.4.])

#crit[
  🤔 §4.4는 "구조 위반을 걸러낸 뒤 95,540개가 남았다"고 적는다. 그런데 58,575 + 95,540 = 154,115 로 입력과 정확히 맞아떨어지니, 95,540은 *남은* 쪽이 아니라 *걸러져 나간* 쪽이다. 실제로 이 데이터셋의 이름이 "self-distillation-excluded"이기도 하다. 숫자는 맞고 문장만 뒤집혔다.
]

그리고 이 체가 쓰는 문턱이 또 특이하다. kinked는 *0.99 이상*, extended는 *0.20 이하* — 배포판의 기본 문턱(0.70/0.40)보다 훨씬 깐깐하다. 애매한 서열을 통째로 버려서 자가 증류 세트의 blueprint를 선명하게 만든 것이다. 65만 개에서 15만 개로 줄어드는 단계가 바로 여기다.#footnote[자가 증류 쪽은 같은 팀이 이미 따로 프리프린트로 낸 적이 있다 \[8\]. 이 논문 §2가 필터를 설명하면서 그쪽을 함께 인용한다. 그리고 2,200만 짜리 naïve 라이브러리도 같은 연구실의 AbNatiV2 \[5\]에서 온 것이다.]

=== 2.4 이황화 손실 다섯 개

NbForge의 나머지 절반은 손실 함수다. 코드는 OpenFold \[10\] 스택을 벤더링해 쓴다. #hl(4)[SG–SG 거리, Cβ–Cβ 거리, S–S–Cβ 각, χ#sub[3] 이면각, 그리고 이황화 쌍에만 거는 distogram 교차엔트로피] — 다섯 항 모두 시스테인에만 적용되고 학습 중에 가중치가 서서히 올라간다.

여기는 논문과 코드가 아주 잘 맞는다. §4.2가 적은 숫자가 `loss/loss.py`의 기본값과 그대로 일치한다. 결합 쌍을 묶어 두는 거리 띠 *\[1.84, 2.26\] Å*, 짝 없는 시스테인을 밀어내는 거리 *4.1 Å*, Cβ–Cβ 평저 구간 *\[2.85, 4.50\] Å*, 각도 목표 *2.0 rad* 과 Huber *δ = 0.04*, distogram *64칸*. 전부 코드의 `PENALTY_WINDOW_MIN`, `THRESH_MIN_ANTI`, `target_angle`, `huber_delta`, `no_bins`에 같은 값으로 들어 있다.

오히려 코드가 논문의 빈자리를 메우는 데가 있다. 논문은 χ#sub[3]에 "두 개의 정규 회전이성질체에 대응하는 이중 봉우리"라고만 적고 그 두 봉우리가 어디인지는 말하지 않는데, 코드는 *+1.6601 rad* 과 *−1.7951 rad*\(σ = 0.50)로 박아 두고 있다.

=== 2.5 다섯 조각이 그림·본문·코드에서 어떻게 이어지나

#wide[
  #table(columns: 5, stroke: none, align: left,
    table.header([*마커*], [*부품*], [*그림*], [*본문*], [*코드 / 데이터*]),
    table.hline(),
    [#text(fill: C1)[*1*]], [구조 분류기 기하 특성 6개], [Fig 2A],
      [§4.1 · Table 6 (계수·평균·표준편차)],
      [`structure_features.py`, `structure_classifier_metadata_2026-01-19.json`],
    [#text(fill: C2)[*2*]], [서열 hallmark 20개], [Fig 2B],
      [§4.1 · Table 7 (20행)],
      [`sequence_predictor.py` L204–215, 같은 JSON의 `hallmarks`],
    [#text(fill: C3)[*3*]], [자가 증류 확신 필터], [Fig 2D],
      [§2 "NbFrame score 0.99 / 0.20"],
      [배포 기본값은 0.70 / 0.40 (`sequence_config.py` L25–26) — *다른 값*],
    [#text(fill: C4)[*4*]], [이황화 손실 5개 항], [Fig 2E],
      [§4.2 (수식 5개)],
      [NbForge `loss/loss.py` 기본값 — *전부 일치*],
    [#text(fill: C5)[*5*]], [구조 모듈 8층], [Fig 2E "x8 layers"],
      [§2 "구조 모듈과 pLDDT 헤드만"],
      [`cli.py`가 `StructureModule(**model_config)`를 직접 세운다],
  )
]

대조에서 어긋난 자리는 셋이다. 문턱(마커 3), 라벨 개수, 그리고 아래 §3.1의 운용 지점이다. 나머지는 수식·표·코드가 서로를 그대로 확인해 준다.

#wide-fig-mn("f2-bot", "imgs/f2-bot.png", "자가 증류 파이프라인과 NbForge 구조",
  "NbForge는 AlphaFold2 구조 모듈 8층이 전부다. 이황화 손실 다섯 항이 그 위에 얹힌다.",
  [Figure 2D–E, Ali 외 2026 \[1\], CC BY 4.0. 마커와 손글씨는 리뷰어가 덧붙임.])

== 3. Results

=== 3.1 분류기는 정말 그만큼 맞히나?

저장소가 929개 구조의 특성·확률·수동 라벨을 CSV로 통째로 공개해 두었다. 그래서 Table 6의 계수 여섯 개와 절편 −0.352만 가지고, 표준화를 수동 라벨 100개 위에서 다시 맞춘 뒤 확률을 처음부터 계산해 봤다.

#lead[929개 전부가 소수점 열째 자리까지 재현된다. 최대 오차 3.18 × 10#super[−10].]

- 테스트 100개에서 구조 분류기 정확도 *94.0%*, ROC-AUC *0.9939*. 혼동행렬도 부록 S8과 같다 — kinked 50/55, extended 44/45, 거짓양성 1 · 거짓음성 5.
- 서열 분류기 *86.0%*, ROC-AUC *0.9394*, 두 분류기 상관 *r = 0.8117*, 일치율 *86%*. 부록이 적은 0.812 · 86%와 그대로 맞는다.

논문의 중심 수식과 *계수* 와 배포 데이터가 서로를 검증한다는 뜻이다. 다만 한 가지 단서가 붙는다.

#crit[
  🤔 위 재현에 쓴 평균과 표준편차는 내가 *수동 라벨 100개 위에서 다시 맞춘 것* 이다. Table 6이 인쇄해 둔 μ·σ를 §4.1 수식에 그대로 넣으면 확률이 최대 *0.41* 까지 어긋난다 — 배포된 점수와 전혀 맞지 않는다.

  이유는 분명하다. Table 6의 μ·σ는 *학습 분할 829개의 표본통계* 다(−62.09 / 133.53 … 소수점 둘째 자리까지 정확히 일치한다). 그런데 같은 표의 캡션은 "Training set: _n_ = 100 manually labelled structures"라고 적는다. 표준화를 실제로 맞춘 집합과 캡션이 가리키는 집합이 다르다.

  영향이 작지 않다. Table 6을 글자 그대로 따라 하면 929개 중 *151개* 의 라벨이 바뀌고, 테스트 정확도가 94%에서 *87%* 로 떨어진다. 수식을 재구현하려는 사람은 표가 아니라 *메타데이터 JSON과 `train_manual_label` 열* 을 봐야 한다.
]

#wow[
  🤯 그런데도 자릿수가 아니라 *열 자리* 까지 맞았다. 표가 어긋났는데도 재현이 된 건, 저자들이 *표준화에 쓴 100개가 어느 것인지 CSV 열(`train_manual_label`)로 표시해 두고* 결과 확률까지 같은 파일에 넣어 두었기 때문이다. 표 하나가 틀려도 데이터를 통째로 내놓으면 독자가 스스로 고쳐 읽을 수 있다.
]

#wide-fig-mn("scatter", "imgs/scatter.png", "구조 분류기와 서열 분류기의 산점도",
  "논문 Figure 2C와 같은 축에, 두 분류기가 실제로 쓰는 유보 구간을 겹쳐 그렸다.",
  [리뷰어가 그림. 데이터는 NbFrame 저장소 \[2\]의 `supplementary_table_all_929_structures.csv`\(Apache 2.0).])

다만 *운용 지점* 하나가 맞지 않는다. 패키지가 배포하는 서열 분류기 기본 문턱(0.40/0.70)에서 부록 S11D와 `sequence_config.py` 주석은 똑같이 "커버리지 78%, 확신 예측 정확도 94.9%"라고 적는다. 같은 표로 다시 재면 *81%* 와 *92.6%* 다. 구조 분류기 쪽(0.25/0.55 → 90% · 98.9%)은 정확히 재현되니, 어긋나는 것은 서열 쪽뿐이다.#footnote[원인을 짚자면 CHANGELOG의 Unreleased 항목이 단서다. "단일 서열 추론 정밀도를 배치 추론과 맞춰, 사용자 지정 문턱에서 같은 라벨이 나오게 했다"고 적혀 있다. 테스트 100개 중 다섯 개가 0.7054 — 문턱 0.70 바로 위에 몰려 있어서, 부동소수점이 조금만 달라져도 커버리지가 움직인다.]

=== 3.2 같은 분류기인데 왜 라벨 개수가 세 번 다른가?

#wide-fig-mn("thr", "imgs/thresholds.png", "929개 구조의 확률 분포와 세 가지 문턱",
  "§4.1이 적은 문턱으로 배포된 표를 다시 세면 논문의 수치가 나오지 않는다.",
  [리뷰어가 그림. 데이터는 NbFrame 저장소 \[2\]의 929개 구조 표.])

#ev("thr")[논문 안에서 kinked 구조의 개수가 세 군데에 서로 다르게 적힌다].

#wide[
  #table(columns: 5, stroke: none, align: left,
    table.header([*출처*], [*kinked*], [*extended*], [*합*], [*재현되나*]),
    table.hline(),
    [Table 7 캡션], [478], [351], [829], [*정확히 재현* — 학습 829개를 0.5로 자른 값],
    [§4.1 본문], [480], [356], [929 (unclear 93)], [안 나옴 — 같은 문턱으로 세면 487 / 343 / 99],
    [Figure 1C 캡션], [481], [346], [827], [안 나옴],
  )
]

#crit[
  🤔 더 눈에 걸리는 것은 문턱 자체다. §4.1은 구조 분류기를 "0.7 초과 kinked, 0.3 미만 extended"로 적는데, 모델 메타데이터·CLI 기본값·문서·§4.3·Figure S6·Figure S11이 전부 *0.55 / 0.25* 를 쓴다. 0.7/0.3은 논문의 다른 어떤 자리와도 맞지 않는다.

  다만 이게 오타는 아니다. 메타데이터의 `n_grey_zone: 88` 을 보고 알았는데, 학습 829개를 (0.3, 0.7)로 자르면 유보 구간이 정확히 88개다. 즉 0.3/0.7은 한때 실제로 쓰이던 설정이고, §4.1 문단만 그 시절에 남겨진 것으로 보인다. 숫자 차이는 1%대라 결론에 영향을 주지 않지만, 재현하려는 사람에게는 *논문 문장이 아니라 배포된 표와 메타데이터가 믿을 만한 기록* 이다.
]

=== 3.3 NbForge는 큰 모델을 따라잡았나?

테스트셋은 *47개* 이고, 일부러 어렵게 짰다. HCDR3 평균 길이 *17.8 ± 4.3* 잔기로 SAbDab 평균(14.7)보다 길고, NCDB 보유 비율이 *31.3%* 다. 비교 대상인 NBB2 \[7\]의 테스트셋은 길이 14.0에 NCDB가 *2.5%* 뿐이라, 그 벤치마크로는 이황화 제약 루프를 아예 시험할 수 없다는 지적이 설득력 있다. 게다가 전부 2022년 12월 이후 공개 구조라 AF3·Boltz1의 학습 컷오프(2021년 9월) 뒤에 있다.

- HCDR3 중앙값 RMSD: NbForge *2.95 Å*, AF3 *2.95 Å*, Boltz1 *3.39 Å*. 신뢰구간이 겹치고 짝지은 검정에서도 구별되지 않는다(AF3 대비 _p_ = 0.49).
- 프레임워크 중앙값 RMSD: NbForge *0.72 Å* 로 AF3 *0.70*, Boltz1 *0.65* 에 *진다*. 논문도 이 점을 숨기지 않고, MSA가 전역 정확도에 아직 기여한다고 적는다.
- NBB2 대비로는 전체 백본과 HCDR3 둘 다 _p_ < 0.001 로 개선된다.

#fig("f3a", "imgs/f3a.png", "영역별 백본 RMSD 분포",
  "프레임워크에서는 지고 HCDR3에서는 비긴다.",
  [Figure 3A, Ali 외 2026 \[1\], CC BY 4.0. 표시는 리뷰어가 덧붙임.])

=== 3.4 이산적 결정은 어떤가?

blueprint 회수율은 네 모델 모두 천장에 가깝다. AF3 *44/47*\(93.6%), NbForge *43/47*, Boltz1 *42/47*\(89.4%), NBB2 *38/47*\(80.8%).#footnote[반올림이 두 자리에서 어긋난다. 43/47 = 91.49% 를 논문은 91.6% 로 올려 적고, 38/47 = 80.85% 는 80.8% 로 내려 적는다(44/47 → 93.6%, 42/47 → 89.4% 는 맞다). 결론이 달라질 수치는 아니지만, 어긋난 두 방향이 모두 NbForge 쪽에 유리하다.] 근소한 차이라 여기서는 모델이 갈리지 않는다.

갈리는 것은 #ev("f4b")[NCDB다]. AF3 *14/15*, NbForge *13/15*, Boltz1 *11/15*, NBB2 *4/15*\(NbForge 대비 McNemar _p_ = 0.004). 같은 체급인 NBB2와 *3.25배* 차이가 나고, NBB2가 실패하는 사례가 대체로 다른 모델이 성공하는 사례라 "공유 결합을 못 맞히는 것과 루프를 잘못 놓는 것이 같이 간다"는 해석이 붙는다.

Table 4의 층화가 이 해석을 받쳐 준다. NCDB가 있는 쪽과 없는 쪽에서 NbForge는 *2.95 → 2.95 Å* 로 전혀 흔들리지 않고 AF3도 *2.75 → 2.97* 로 버티는데, Boltz1은 *2.92 → 3.58* 로 눈에 띄게 나빠진다. 긴 루프에 공유 제약이 걸린 자리가 바로 큰 모델이 미끄러지는 자리라는 뜻이다.

=== 3.5 라이브러리 규모에서는?

#margin-img("imgs/funnel.png", "자가 증류 깔때기", [벤치마크 1은 §2.3 깔때기에서 *걸러져 나간* 95,540개에서 왔다.])
47개짜리 테스트셋으로는 "실제 심사 규모에서도 되느냐"를 답할 수 없다. 그래서 저자들은 시스테인 4–5개를 가진 라이브러리 서열 *31,172개* 와 *132,103개* 를 접어 NCDB 형성률을 잰다. NbForge *76.4%* · *78.4%*, NBB2 *34.8%* · *44.1%*, Ibex *34.1%* · *39.4%*. 각각 *2.20배* 와 *1.78배* 차이이고, 이쪽은 표본이 커서 흔들릴 여지가 적다.

#crit[
  🤔 다만 Figure 4B의 y축이 *30%에서 시작한다.* 76 대 35는 2.2배인데 30% 위로 잰 막대 높이로는 *9.7배* 가 된다. 이미 2배 넘게 이기고 있으니 0부터 그려도 결론은 똑같고, 오히려 더 믿음직했을 것이다. 같은 그림에서 두 번째 데이터셋 크기가 본문(132,103)과 그림(132,092)에서 11개 다르기도 하다.
]

#pair("f4b",
  img("imgs/f4b_orig.png", "논문 Figure 4B 원본"),
  img("imgs/f4b_redraw.png", "같은 수치를 0부터 그린 판"),
  "같은 숫자, 다른 인상. 왼쪽은 y축이 30%에서 시작한다.",
  [왼쪽: Figure 4B, Ali 외 2026 \[1\], CC BY 4.0, 자르기만 하고 주석 없음. 오른쪽: 같은 수치로 리뷰어가 다시 그림.],
  left-label: "논문 Figure 4B (y축 30% 시작)",
  right-label: "같은 수치, 0부터")

=== 3.6 속도와 다운스트림

NbForge는 서열 하나를 *1초 미만* 에 접는다. CPU에서도 그렇다. 같은 47개에 AF3와 Boltz1은 MSA까지 포함해 약 1분, MSA 없이도 약 40초가 걸린다(Quadro RTX 8000 GPU, Xeon Platinum 8263). 다만 이 비교는 NbForge 쪽 선택 단계인 OpenMM 에너지 최소화를 괄호 안에 따로 적어 두고 있으니, 기본 설정으로 돌리면 그만큼 더 든다는 점은 같이 봐야 한다.

실용적으로 더 와닿는 결과는 도킹 쪽이다. AlphaFold 2.3 Multimer에 나노바디 단량체를 템플릿으로 넣는 실험에서, NbForge 템플릿은 성공률(DockQ ≥ 0.23)을 *약 47%* 로 올린다. MSA만 쓰거나 NBB2 템플릿을 쓰면 약 *30%*, 템플릿이 아예 없으면 약 *10%* 다.#footnote[*DockQ* — 복합체 예측 품질을 0–1로 매기는 지표. 0.23이 CAPRI의 "acceptable" 경계이고, 0.8 이상이면 고정밀로 친다.]

#crit[
  🤔 본문은 NbForge가 고정밀 구간(DockQ > 0.8)에서도 "실험 템플릿이 세운 천장에 근접한다"고 적는데, Figure 4D를 보면 그 구간은 NbForge가 20% 아래고 실험 템플릿 대조군은 40%를 넘는다. 전체 분포가 좋은 쪽으로 밀린 것은 분명하지만, 고정밀 구간만 떼어 보면 아직 절반에 못 미친다.
]

=== 3.7 코드가 더 말해 주는 것

- *배포판은 이미 논문의 모델이 아니다.* 패키지의 기본 구조 분류기는 2026-06-13판이고, 논문의 2026-01-19판과 특성이 다르다. FR2 용매 접근도는 44·54 평균에서 *44번 하나* 로 줄었고(코드 주석이 "54번은 거의 잡음이었다"고 적는다), 접촉 밀도는 루프 길이로 나누지 않는 *접촉 잔기 수* 로 바뀌었다. 뒤쪽 변경은 §2.1에서 사람과 군집이 엇갈렸던 바로 그 자리 — "긴 루프에 국소 접촉 하나"를 다루는 방식 — 를 정면으로 손본 것이다.
- *NbForge에 실린 NbFrame은 논문판이다.* NbForge 저장소는 NbFrame을 통째로 벤더링하면서 2026-01-19 모델만 넣어 두었다. 그래서 지금 `pip install nbframe` 한 것과 `nbforge --nbframe`으로 얻는 점수가 서로 다를 수 있다.
- *어닐링 기간이 100배 다르다.* §4.2는 이황화 손실 가중치가 "첫 100,000 스텝에 걸쳐" 0에서 1로 오른다고 적는데, 코드 기본값 `ramp_steps`는 *1,000* 이다. 실제 학습 설정은 체크포인트 안에 들어 있고 저장소에 설정 파일이 없어서, 어느 쪽이 쓰였는지는 코드만으로는 확인되지 않는다.
- *distogram 목표가 첫 칸이다.* 논문은 "SG–SG 2.05 Å에 해당하는 목표 칸"이라고 적지만, distogram의 최소 칸 경계가 2.3125 Å이다. 즉 목표는 언제나 *0번 칸* 이고, 이 항은 "2.05 Å를 맞혀라"가 아니라 "가장 가까운 칸에 넣어라"로 동작한다.
- 덧붙여 `loss.py`에는 프레임마다 손실을 평균 내는 `trajectory_mean`이 정의돼 있지만 *한 번도 호출되지 않는다.* 그렇다고 손실 전체가 마지막 프레임만 보는 건 아니다 — 백본 FAPE는 `backbone_loss(traj=...)`로 구조 모듈 8층의 프레임을 모두 평균한다. 마지막 프레임만 쓰는 것은 곁사슬 FAPE와 pLDDT, 그리고 이황화 다섯 항이다.

== 4. Conclusion

좋은 논문이다. 주장이 분명하고(이산적 결정을 평가 지표에 올리자), 그 주장을 자기 모델로 증명하고, 코드와 가중치와 데이터를 전부 공개했다. 무엇보다 929개 구조 표를 그대로 내놓은 덕에 중심 수식을 끝까지 따라가 재현할 수 있었다 — 리뷰를 쓰면서 이렇게 깨끗하게 맞아떨어진 적은 많지 않다.

열어 두고 싶은 질문 몇 가지.

- *blueprint 회수율을 NbFrame으로 재는 것은 어디까지 공정한가.* NbForge의 학습 데이터가 NbFrame 일치 여부로 걸러졌고, 평가도 NbFrame 구조 분류기로 한다. 다행히 AF3가 NbForge보다 높게 나와서 이 지표가 NbForge 쪽으로 기울어 있지 않다는 증거가 되지만, 세 번째 독립 기준이 있으면 더 좋겠다.
- *서열 분류기 86%는 어느 운용 지점의 숫자인가.* 헤드라인 86%는 0.5로 자른 전수 기준이고, 실제 도구는 19%를 유보한 뒤 나머지에서 92.6%를 낸다(부록은 22% 유보에 94.9%라고 적는다). 라이브러리 심사에 쓰는 도구라면 뒤쪽 숫자가 사용자가 실제로 만나는 값이다.
- *0.99 / 0.20 이라는 필터가 무엇을 배제했을까.* 자가 증류 세트는 blueprint가 선명한 서열만 모은 것이다. 그런데 설계에서 정말 어려운 것은 애매한 중간지대다. 그 지대를 학습에서 빼면 모델이 거기서 어떻게 행동하는지는 알 수 없게 된다. 저자들도 "범위를 좁힌다"고 인정하지만, 이 부분만 따로 보는 실험이 있으면 좋겠다.
- 그리고 2026-06-13 분류기로 논문의 표를 다시 그리면 숫자가 어떻게 바뀌는지. 접촉 특성의 정의가 바뀌었으니 blueprint 라벨 자체가 조금씩 움직일 것이다. 이건 내가 돌려 볼 수 있는 일이라, 따로 글을 쓸지도 모르겠다.

읽어 주셔서 감사하다. 틀린 곳이나 더 볼 만한 각도가 있으면 알려 주시면 좋겠다.

== References

+ Ali M, Jaskolowski M, Greenig M, Nguyen TH, Crnogaj M, Smorodina E, Ramon A, Zhao H, Fernández-Quintero ML, Ghedin E, Greiff V, Sormanni P. #link("https://doi.org/10.64898/2026.02.13.705647")[Disulphide and sequence-encoded conformational priors guide nanobody structure prediction]. bioRxiv, 2026-02-13 (CC BY 4.0). — 이 글이 다루는 논문
+ #link("https://github.com/Mateusz-Jaskolowski/NbFrame")[Mateusz-Jaskolowski/NbFrame] — NbFrame 소스·모델 파일·929개 구조 보충표 (Apache 2.0, 커밋 `1834111`, 2026-09-23)
+ #link("https://gitlab.doc.ic.ac.uk/sormanni-lab/nbforge")[sormanni-lab/nbforge] — NbForge 소스·학습 코드·가중치 (Apache 2.0)
+ Fernández-Quintero ML #emph[et al.] #link("https://doi.org/10.1002/pro.5176")[On the humanization of VHHs: prospective case studies, experimental and computational characterization of structural determinants for functionality]. Protein Science, 2024. — 논문의 \[35\]
+ Ramon A, Frassetto N, Zhao H, Xu X, Greenig M, Onuoha S, Sormanni P. #link("https://doi.org/10.1101/2025.10.31.685806")[Deep learning assessment of nativeness and pairing likelihood for antibody and nanobody design with AbNatiV2]. bioRxiv, 2025. — 2,200만 서열 라이브러리의 출처, 논문의 \[36\]
+ Dunbar J, Krawczyk K, Leem J, Baker T, Fuchs A, Georges G, Shi J, Deane CM. #link("https://doi.org/10.1093/nar/gkt1043")[SAbDab: the structural antibody database]. Nucleic Acids Research 42(D1):D1140–D1146, 2014. — 논문의 \[37\]
+ Abanades B, Wong WK, Boyles F, Georges G, Bujotzek A, Deane CM. #link("https://doi.org/10.1038/s42003-023-04927-7")[ImmuneBuilder: deep-learning models for predicting the structures of immune proteins]. Communications Biology, 2023. — NanoBodyBuilder2, 논문의 \[45\]
+ Ali M, Jaskolowski M, Greenig M, Crnogaj M, Smorodina E, Zhao H, Greiff V, Sormanni P. #link("https://doi.org/10.64898/2025.12.01.691162")[Improving nanobody structure prediction with self-distillation]. bioRxiv, 2025. — 같은 팀의 선행 프리프린트, 논문의 \[44\]
+ Kenlay H, Dreyer FA, Cutting D, Nissley D, Deane CM. #link("https://doi.org/10.1093/bioinformatics/btae576")[ABodyBuilder3: improved and scalable antibody structure predictions]. Bioinformatics 40\(10):btae576, 2024. — NbForge가 구조와 학습 목표를 가져온 쪽, 논문의 \[72\]
+ Ahdritz G, Bouatta N, #emph[et al.] #link("https://doi.org/10.1038/s41592-024-02272-z")[OpenFold: retraining AlphaFold2 yields new insights into its learning mechanisms and capacity for generalization]. Nature Methods 21\(8):1514–1524, 2024. — NbForge가 벤더링한 스택, 논문의 \[73\]

_Format modeled on #link("https://ramith.fyi/posts/2023-02-10-esm-2-evolutionary-scale-prediction-of-atomic-level-protein-structure-with-a-language-model/")[Ramith Hettiarachchi's ESM-2 review]._

#review-scripts()
