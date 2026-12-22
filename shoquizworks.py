import random

# quiz here
data = {
    "title": "Test Quiz Data",
    "questions": {
        "Works": {
            "prompts": ["Is the software working?"],
            "answers": ["Yes"]
        },
        "Hello": {
            "prompts": ["Say Hi"],
            "answers": ["Hi"]
        }
    }
}

def study():
    print("\nStudy Mode")
    qs = data["questions"]
    for key in qs:
        ans = qs[key]["answers"]
        txt = ", ".join(ans)
        print(key + ": " + txt)
    input("\nOK to return.")

def quiz():
    print("\nQuiz Mode")
    qs_items = list(data["questions"].items())
    random.shuffle(qs_items)

    wrong = {}

    for key, item in qs_items:
        # Pick one prompt
        p = item["prompts"][0]
        ans = input(p + " ").strip().lower()

        # Check correctness manually (NumWorks-friendly)
        correct_list = item["answers"]
        found = False
        for c in correct_list:
            if ans == c.lower():
                found = True

        if found:
            print("Correct!\n")
        else:
            print("Incorrect.")
            print("Correct: " + ", ".join(correct_list) + "\n")
            wrong[key] = ans

    print("\nResults")
    if len(wrong) == 0:
        print("Perfect score!")
    else:
        for key in wrong:
            need = ", ".join(data["questions"][key]["answers"])
            print(key)
            print("You said: " + wrong[key])
            print("Correct: " + need + "\n")

    input("OK to return.")

def main():
    while True:
        print("\n=== ShoQuiz ===")
        print("1. Study")
        print("2. Exit")
        c = input("Choice: ").strip()

        if c == "1":
            study()
        elif c == "2":
            print("done")
            return
        else:
            print("Invalid option.")

main()