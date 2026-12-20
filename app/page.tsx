import Image from "next/image";
import courier from "../public/courier.png";
import rider from "../public/rider.png";
import { DeliveryStory } from "./delivery-story";
import badge from "./icon.png";

/** 내려받는 주소가 생기면 여기에 넣는다. 비어 있는 동안에는 준비 중이라고 보여 준다. */
const DOWNLOAD_URL: string | null = null;

const facts = [
  ["쓸 수 있는 컴퓨터", "macOS 14 이상인 Mac"],
  ["회원가입", "없어요. 열자마자 바로 적어요."],
  ["내 할 일이 저장되는 곳", "내 Mac 안에만 저장해요. 다른 곳으로 보내지 않아요."],
  ["조용히 쓰고 싶을 때", "목소리와 배달원을 각각 끌 수 있어요."],
];

const wrap = "mx-auto w-full max-w-[1120px] px-5 sm:px-8";

export default function Home() {
  return (
    <>
      <header className={`${wrap} flex h-16 items-center gap-2 font-bold`}>
        <Image src={badge} alt="" width={28} height={28} />
        할일배달부
      </header>

      <main>
        <section className="relative flex flex-col overflow-hidden lg:min-h-[min(calc(100dvh-64px),820px)]">
          <div className={`${wrap} pt-8 lg:my-auto lg:pb-16 lg:pt-0`}>
            <h1 className="text-[clamp(3.25rem,min(11vw,15dvh),7.5rem)] font-extrabold leading-[1.08] tracking-[-0.045em]">
              미루던일,
              <br />
              늦지않게,
              <br />
              정시배달
            </h1>
            <p className="mt-6 max-w-[30rem] text-lg leading-relaxed text-secondary sm:text-xl">
              음식 대신 할 일을 정시에 배달해 드려요.
              <br />
              하던 일을 제시간에 멈추도록 돕는 Mac 메뉴바 앱이에요.
            </p>
            <div className="mt-8">
              <Download />
            </div>
          </div>
          {/* 배달원은 글과 버튼 앞으로 지나가고, 버튼은 그대로 눌린다. */}
          <div className="pointer-events-none relative z-10 mt-6 h-[200px] sm:h-[300px] lg:absolute lg:inset-x-0 lg:bottom-0 lg:mt-0 lg:h-[420px]">
            <div className="absolute inset-x-0 bottom-0 h-1 bg-track" />
            <div className="fill-road absolute bottom-0 left-0 h-1 w-[72%] bg-mint sm:w-[78%]" />
            <Image
              src={rider}
              alt="민트색 오토바이를 타고 달리는 배달원"
              loading="eager"
              fetchPriority="high"
              sizes="(max-width: 640px) 200px, 400px"
              className="ride-in absolute bottom-[3px] left-[42%] h-[180px] w-auto sm:left-[52%] sm:h-[280px] lg:left-[56%] lg:h-[380px]"
            />
          </div>
        </section>

        <section className={`${wrap} py-24 sm:py-36`}>
          <h2 className="max-w-[18em] text-3xl font-bold leading-snug tracking-tight sm:text-5xl sm:leading-tight">
            알림을 못 봐서 늦는 게 아니에요. 멈추지 못해서 늦어요.
          </h2>
          <p className="mt-6 max-w-[36rem] text-base leading-relaxed text-secondary sm:text-lg">
            설문에 답한 4명 중 3명은 알림을 받고도 하던 일을 계속하거나 알람을 다시 맞췄어요. 이유로 가장 많이 고른 답은
            “흐름이 끊길까 봐”였어요.
          </p>
          <p className="mt-4 max-w-[36rem] text-base leading-relaxed sm:text-lg">
            그래서 더 크게 울리는 대신, 배달처럼 오는 길을 보여 줘요. 언제 도착하는지 알면 미리 마무리할 수 있으니까요.
          </p>
        </section>

        <section id="how" className={wrap}>
          <h2 className="text-3xl font-bold tracking-tight sm:text-5xl">
            오후 11시, <span className="whitespace-nowrap">‘강아지 약 먹이기’를</span> 적어놓으면,
          </h2>
          <div className="mt-6">
            <DeliveryStory />
          </div>
        </section>

        <section className={`${wrap} py-24 sm:py-32`}>
          <h2 className="text-3xl font-bold tracking-tight sm:text-5xl">받기 전에 알아 두세요</h2>
          <dl className="mt-10 border-t border-line">
            {facts.map(([name, text]) => (
              <div key={name} className="grid gap-1 border-b border-line py-5 sm:grid-cols-[16rem_1fr] sm:gap-8">
                <dt className="font-bold">{name}</dt>
                <dd className="text-secondary">{text}</dd>
              </div>
            ))}
          </dl>
        </section>

        <section className="overflow-hidden">
          <div className={`${wrap} flex flex-col gap-10 md:flex-row md:items-end md:justify-between`}>
            <div className="md:pb-16">
              <h2 className="text-4xl font-bold leading-tight tracking-tight sm:text-6xl sm:leading-tight">
                오늘 미룬 일,
                <br />몇 시에 받을까요?
              </h2>
              <div className="mt-8">
                <Download />
              </div>
            </div>
            <Image
              src={courier}
              alt="치킨 상자를 내려놓는 배달원"
              sizes="(max-width: 768px) 280px, 420px"
              className="h-auto w-[280px] self-end md:w-[420px]"
            />
          </div>
          <div className="h-1 bg-mint" />
        </section>
      </main>

      <footer className={`${wrap} py-10 text-sm leading-relaxed text-secondary`}>
        이 앱은 배달앱을 패러디한 작품으로, 특정 배달앱과 관련이 없습니다.
      </footer>
    </>
  );
}

function Download() {
  const button =
    "inline-flex min-h-12 items-center rounded-button bg-mint px-6 font-semibold text-on-mint transition-opacity hover:opacity-85 active:opacity-75";
  if (DOWNLOAD_URL) {
    return (
      <a href={DOWNLOAD_URL} className={button}>
        Mac용 내려받기
      </a>
    );
  }
  return (
    <div className="flex flex-wrap items-center gap-x-5 gap-y-3">
      <a href="#how" className={button}>
        어떻게 오는지 보기
      </a>
      <p className="text-sm text-secondary">내려받기는 준비 중이에요.</p>
    </div>
  );
}
