"use client";

import Image from "next/image";
import { useEffect, useRef, useState } from "react";
import courier from "../public/courier.png";
import rider from "../public/rider.png";
import badge from "./icon.png";

const stages = ["예정", "준비하기", "곧 도착", "도착"];

// 문구는 앱에서 실제로 나오는 것과 같다. (mac-app/Sources/Reminder.swift)
// 막대는 앱처럼 할 일을 적은 때(오후 9:00) 0에서 시작해 정한 시간에 1이 된다.
const steps = [
  {
    clock: "오후 9:00",
    stage: 0,
    left: "2시간 남음",
    menu: "2시간",
    progress: 0,
    message: null,
    title: "적어 두고, 하던 일에 집중해요",
    body: "11시로 정해놓고 9시부터 열심히 작업해요. 시간은 배달원이 챙길게요.",
  },
  {
    clock: "오후 10:30",
    stage: 0,
    left: "30분 남음",
    menu: "30분",
    progress: 0.75,
    message: "슬슬 준비하세요. 30분 남았습니다.",
    title: "작업에 빠져 있어도 알려 줘요",
    body: "한창 작업하다 보면 어느새 10시 30분. 설정해놓은 시간이 가까워지면 30분 전부터 ‘이제 슬슬 준비하세요’ 알림이 울려요.",
  },
  {
    clock: "오후 10:45",
    stage: 1,
    left: "15분 남음",
    menu: "15분",
    progress: 0.875,
    message: "슬슬 준비하세요. 15분 남았습니다.",
    title: "마무리할 시간을 먼저 드려요",
    body: "하던 일을 갑자기 끊지 않아요. 한 단락 끝낼 수 있게 15분, 10분, 5분 전에 알려요.",
  },
  {
    clock: "오후 10:55",
    stage: 2,
    left: "5분 남음",
    menu: "5분",
    progress: 0.96,
    message: "5분 전입니다. 지금 마무리하셔도 됩니다.",
    title: "어디까지 왔는지 보여요",
    body: "메뉴바만 봐도 남은 시간을 알 수 있어요. 화면을 안 보고 있어도 목소리로 읽어 줘요.",
  },
  {
    clock: "오후 11:00",
    stage: 3,
    left: "할 시간이에요",
    menu: "지금",
    progress: 1,
    message: "시간이 됐습니다. 하던 일은 잠시 멈춰주세요",
    title: "정시에 도착해요",
    body: "10초 전부터 카운트다운이 들려요. 시간이 되면 배달원이 화면을 가로질러 와서 상자를 놓고 가요.",
  },
  {
    clock: "오후 11:05",
    stage: 3,
    left: "5분 지남",
    menu: "지금",
    progress: 1,
    message: "조금 늦어지고 있습니다. 더 늦기전에 마무리해주세요.",
    title: "늦어도 두 번만 더 알려요",
    body: "5분 뒤와 10분 뒤에 한 번씩이에요. 그 뒤로는 울리지 않아요.",
  },
];

/** 아래로 읽어 내려가면 시간이 흐르고, 배달 카드 속 배달원이 그만큼 달린다. */
export function DeliveryStory() {
  const [active, setActive] = useState(0);
  const list = useRef<HTMLOListElement>(null);

  useEffect(() => {
    const observer = new IntersectionObserver(
      (entries) => {
        for (const entry of entries) {
          if (entry.isIntersecting) setActive(Number((entry.target as HTMLElement).dataset.step));
        }
      },
      // 화면 가운데보다 조금 아래의 얇은 띠에 닿은 단계를 지금 단계로 본다.
      { rootMargin: "-62% 0px -37% 0px" },
    );
    for (const item of list.current?.children ?? []) observer.observe(item);
    return () => observer.disconnect();
  }, []);

  const step = steps[active];

  return (
    <div className="md:grid md:grid-cols-2 md:gap-16">
      {/* 같은 내용이 옆의 글에 모두 있어서 화면 읽기 프로그램에는 숨긴다. */}
      <div aria-hidden className="sticky top-0 z-10 bg-background py-4 md:order-2 md:flex md:h-dvh md:items-center">
        <div className="w-full overflow-hidden rounded-card bg-panel">
          <MenuBar text={step.menu} progress={step.progress} />
          <div className="p-3 sm:p-8 md:pb-16">
            <Card step={step} />
          </div>
        </div>
      </div>

      <ol ref={list} className="pb-[20vh] md:pb-0">
        {steps.map((item, index) => (
          <li
            key={item.clock}
            data-step={index}
            className={`flex min-h-[58vh] flex-col justify-center transition-opacity duration-300 md:min-h-[80vh] ${
              index === active ? "" : "motion-safe:opacity-35"
            }`}
          >
            <p className="text-4xl font-bold tabular-nums tracking-tight sm:text-6xl">{item.clock}</p>
            <h3 className="mt-4 text-xl font-bold sm:text-2xl">{item.title}</h3>
            <p className="mt-2 max-w-[28rem] text-base leading-relaxed text-secondary sm:text-lg">{item.body}</p>
            {item.message && <p className="sr-only">앱이 알려 주는 말: {item.message}</p>}
          </li>
        ))}
      </ol>
    </div>
  );
}

function MenuBar({ text, progress }: { text: string; progress: number }) {
  return (
    <div className="flex h-9 items-center justify-end gap-1.5 border-b border-line px-4 text-[13px] tabular-nums">
      <Image src={badge} alt="" width={18} height={18} />
      <span className="h-[7px] w-7 overflow-hidden rounded-full bg-track">
        <span
          className="block h-full origin-left bg-mint transition-transform duration-700"
          style={{ transform: `scaleX(${progress})` }}
        />
      </span>
      <span className="w-8">{text}</span>
    </div>
  );
}

function Card({ step }: { step: (typeof steps)[number] }) {
  const arrived = step.stage === 3;
  return (
    <div className="ml-auto max-w-[400px] rounded-card border border-line bg-card p-4 shadow-[0_12px_32px_rgb(0_0_0/0.14)] sm:p-5">
      <p className="flex items-center gap-1.5 text-[13px] font-bold">
        <Image src={badge} alt="" width={20} height={20} />
        할일배달부
      </p>
      <p className="mt-1 text-[21px] font-bold tabular-nums sm:text-2xl">
        오후 11:00 {arrived ? "도착했어요" : "도착 예정"}
      </p>
      <p className="mt-0.5 text-[13px] text-secondary sm:text-sm">{step.left} · 강아지 약</p>
      <p className="mt-2 min-h-5 text-[13px] font-medium sm:text-sm">{step.message}</p>
      <Road stage={step.stage} />
    </div>
  );
}

/** 앱의 DeliveryRoad와 같은 모양. 첫 점과 끝 점은 양 끝에서 36px 안쪽에 있다. */
function Road({ stage }: { stage: number }) {
  const arrived = stage === stages.length - 1;
  const at = (index: number) => `calc(36px + (100% - 72px) * ${index / (stages.length - 1)})`;
  return (
    <div className="relative mt-2 h-[86px]">
      <div className="absolute inset-x-0 top-[61px] h-[3px] rounded-full bg-track" />
      <div
        className="absolute left-0 top-[61px] h-[3px] rounded-full bg-mint transition-[width] duration-700"
        style={{ width: arrived ? "100%" : at(stage) }}
      />
      {stages.map((name, index) => (
        <div key={name} className="absolute top-[58px] -translate-x-1/2 text-center" style={{ left: at(index) }}>
          <span
            className={`mx-auto block size-[9px] rounded-full transition-colors duration-700 ${
              index <= stage ? "bg-mint" : "border-2 border-track bg-card"
            }`}
          />
          <span
            className={`mt-1 block whitespace-nowrap text-[11px] ${index === stage ? "font-bold" : "text-secondary"}`}
          >
            {name}
          </span>
        </div>
      ))}
      <div
        className="absolute top-0 h-[61px] w-[76px] -translate-x-1/2 transition-[left] duration-700"
        style={{ left: at(stage) }}
      >
        <Image
          src={rider}
          alt=""
          sizes="76px"
          className={`absolute bottom-0 left-1/2 h-[58px] w-auto max-w-none -translate-x-1/2 transition-opacity duration-300 ${arrived ? "opacity-0" : ""}`}
        />
        <Image
          src={courier}
          alt=""
          sizes="76px"
          className={`absolute bottom-0 left-1/2 h-[60px] w-auto max-w-none -translate-x-1/2 transition-opacity duration-300 ${arrived ? "" : "opacity-0"}`}
        />
      </div>
    </div>
  );
}
